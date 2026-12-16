"""Three-way merge for versioned CRM collections. Missing values represent deletion."""
from copy import deepcopy
import hashlib
import json

_MISSING = object()


def merge_record(base, local, remote, path=(), choices=None):
    if local == base:
        return remote, []
    if remote == base or local == remote:
        return local, []
    if all(isinstance(v, dict) for v in (base, local, remote)):
        result, conflicts = {}, []
        for key in sorted(base.keys() | local.keys() | remote.keys()):
            value, issues = merge_record(base.get(key, _MISSING), local.get(key, _MISSING),
                                         remote.get(key, _MISSING), (*path, key), choices)
            if value is not _MISSING:
                result[key] = value
            conflicts.extend(issues)
        return result, conflicts
    if (len(path) == 2 and path[0] == 'rows' and
            all(isinstance(v, list) for v in (base, local, remote)) and
            len(base) == len(local) == len(remote)):
        result, conflicts = [], []
        for index, values in enumerate(zip(base, local, remote)):
            value, issues = merge_record(*values, (*path, index), choices)
            result.append(value)
            conflicts.extend(issues)
        return result, conflicts
    if path and path[-1] == 'updatedAt':
        return remote, []
    if choices and tuple(path) in choices and isinstance(choices[tuple(path)], dict):
        return choices[tuple(path)]['value'], [list(path)]
    if choices and choices.get(tuple(path)) == 'local':
        return local, [list(path)]
    return remote, [list(path)]


# Each list is merged by stable record ID. Other fields remain atomic.
COLLECTIONS = {
    'clients': {'data': 'id'},
    'products': {'items': 'id'},
    'deliveries': {'items': 'id'},
    'orders': {'items': 'id'},
    'auditOnly': {'entries': '__audit__'},
    'knowledgeBase': {'versions': 'id'},
    'messages': {},
    'stock': {'items': 'id', 'movements': 'id'},
    'manualDeals': {'rows': 21},
    'finance': {'transactions': 'id', 'closedPeriods': 'id'},
    'appointments': {'events': 'id'},
    'serviceCatalog': {'items': 'id'},
    'workspace': {'notes': 'id', 'revenuePlans': 'id'},
    'dashboardNotes': {'notes': 'id'},
    'revenuePlans': {'revenuePlans': 'id'},
}


def index_records(rows, key):
    result = {}
    if not isinstance(rows, list):
        raise ValueError('Invalid collection')
    for row in rows:
        try:
            identifier = (hashlib.sha256(json.dumps(row, sort_keys=True, ensure_ascii=False).encode()).hexdigest()
                          if key == '__audit__' else row[key])
        except (KeyError, IndexError, TypeError):
            raise ValueError('Missing record ID') from None
        if not isinstance(identifier, str) or not identifier.strip():
            raise ValueError('Missing record ID')
        if identifier in result and result[identifier] != row:
            raise ValueError('Conflicting duplicate record ID')
        result[identifier] = row
    return result


def merge_snapshot(scope, base, local, remote, choices=None):
    """Return a merged snapshot and conflict paths. Never commit partial conflicts."""
    if scope not in COLLECTIONS or not all(isinstance(v, dict) for v in (base, local, remote)):
        return None, [[scope]]
    fields = COLLECTIONS[scope]
    result, conflicts = {}, []
    try:
        for field in sorted(base.keys() | local.keys() | remote.keys()):
            if field in ('baseRevision',):
                continue
            if field not in fields:
                value, issues = merge_record(base.get(field, _MISSING), local.get(field, _MISSING),
                                             remote.get(field, _MISSING), (field,), choices)
            else:
                maps = [index_records(v.get(field, []), fields[field]) for v in (base, local, remote)]
                merged, issues = [], []
                # Preserve server ordering, then append newly created local records.
                for identifier in dict.fromkeys([*maps[2], *maps[1], *maps[0]]):
                    value, problems = merge_record(*(m.get(identifier, _MISSING) for m in maps),
                                                   (field, identifier), choices)
                    if value is not _MISSING:
                        merged.append(value)
                    issues.extend(problems)
                value = merged
            if value is not _MISSING:
                result[field] = deepcopy(value)
            conflicts.extend(issues)
    except ValueError:
        return None, [[scope, 'invalid_record_ids']]
    return result, conflicts


def value_at(snapshot, path):
    value = snapshot
    for part in path:
        if isinstance(value, dict):
            value = value.get(part, _MISSING)
        elif isinstance(value, list) and isinstance(part, int):
            value = value[part] if 0 <= part < len(value) else _MISSING
        elif isinstance(value, list):
            value = next((row for row in value if isinstance(row, dict) and row.get('id') == part
                          or isinstance(row, list) and len(row) > 21 and row[21] == part), _MISSING)
        else:
            return None
    return None if value is _MISSING else value


def record_changes(scope, before, after):
    """Yield stable record IDs and their new values, including tombstones."""
    for field, key in COLLECTIONS.get(scope, {}).items():
        try:
            old = index_records((before or {}).get(field, []), key)
            new = index_records((after or {}).get(field, []), key)
        except (ValueError, AttributeError):
            continue
        for identifier in old.keys() | new.keys():
            if old.get(identifier) != new.get(identifier):
                yield field, identifier, new.get(identifier)


def compare_without_base(scope, local, remote, choices=None):
    """Conservative legacy review. Every unprovable difference requires a choice."""
    if scope not in COLLECTIONS:
        return None, [[scope]]
    result, paths = {}, []
    try:
        for field in sorted(local.keys() | remote.keys()):
            if field in ('baseRevision', 'mergeProtocol'):
                continue
            key = COLLECTIONS[scope].get(field)
            if key is None:
                a, b = local.get(field, _MISSING), remote.get(field, _MISSING)
                if a == b:
                    value = b
                else:
                    path = (field,)
                    value = (choices or {}).get(path, 'remote')
                    value = a if value == 'local' else value['value'] if isinstance(value, dict) else b
                    paths.append(list(path))
                if value is not _MISSING:
                    result[field] = deepcopy(value)
                continue
            left = index_records(local.get(field, []), key)
            right = index_records(remote.get(field, []), key)
            rows = []
            for identifier in dict.fromkeys([*right, *left]):
                a, b = left.get(identifier, _MISSING), right.get(identifier, _MISSING)
                value = b
                if a != b:
                    path = (field, identifier)
                    choice = (choices or {}).get(path)
                    value = a if choice == 'local' else choice['value'] if isinstance(choice, dict) else b
                    paths.append(list(path))
                if value is not _MISSING:
                    rows.append(deepcopy(value))
            result[field] = rows
    except ValueError:
        return None, [[scope]]
    return result, paths
