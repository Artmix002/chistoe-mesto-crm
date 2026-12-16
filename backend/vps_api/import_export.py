"""Import explicitly prepared CRM snapshot payloads into an empty VPS database.

A CRM local backup is a different format and must not be passed to this tool.
Validation checks the transport envelope and basic field types, not whether all
sources have been exported, whether records are valid, or migration completeness.
"""
import argparse
import json
import os

# Field types are based on the payload produced by lib/sync_payload.dart.
# Missing fields must not be silently treated as empty data during migration.
SNAPSHOT_FIELDS = {
    'clients': {'data': list},
    'stock': {'items': list, 'movements': list},
    'products': {'items': list},
    'deliveries': {'items': list},
    'manualDeals': {'headers': list, 'rows': list},
    'finance': {'transactions': list, 'closedPeriods': list, 'categories': list},
    'appointments': {'events': list},
    'serviceCatalog': {'items': list},
    'workspace': {'notes': list, 'revenuePlans': list, 'settings': dict},
    'dashboardNotes': {'notes': list},
    'revenuePlans': {'revenuePlans': list},
    'knowledgeBase': {'content': str, 'versions': list},
    'messages': {'quickReplyTemplates': list, 'assignees': dict, 'tags': dict,
                 'pendingMessages': list, 'vkAppointmentMessageIds': dict},
    'auditOnly': {'entries': list},
}

OBJECT_LIST_FIELDS = {
    'clients': ('data',),
    'stock': ('items', 'movements'),
    'products': ('items',),
    'deliveries': ('items',),
    'finance': ('transactions', 'closedPeriods'),
    'appointments': ('events',),
    'serviceCatalog': ('items',),
    'workspace': ('notes', 'revenuePlans'),
    'dashboardNotes': ('notes',),
    'revenuePlans': ('revenuePlans',),
    'knowledgeBase': ('versions',),
    'messages': ('pendingMessages',),
    'auditOnly': ('entries',),
}

# The client tracks one revision counter for these three related scopes.
REVISION_SCOPES = {'dashboardNotes': 'workspace', 'revenuePlans': 'workspace'}


def validate_payloads(payloads):
    """Reject malformed or wrong-format files before opening the database."""
    if not isinstance(payloads, dict) or not payloads:
        raise ValueError('Expected a non-empty object of snapshot payloads')
    for scope, payload in payloads.items():
        if scope not in SNAPSHOT_FIELDS:
            raise ValueError(f'Unsupported snapshot scope: {scope}')
        if not isinstance(payload, dict):
            raise ValueError(f'Snapshot {scope} must be an object, not a local backup list')
        if (type(payload.get('schemaVersion')) is not int or
                payload.get('schemaVersion') != 3 or
                payload.get('kind') != 'snapshot' or
                payload.get('scope') != scope):
            raise ValueError(f'Invalid snapshot envelope for {scope}')
        for field, expected_type in SNAPSHOT_FIELDS[scope].items():
            if not isinstance(payload.get(field), expected_type):
                raise ValueError(f'Missing or invalid field {scope}.{field}')
        for field in OBJECT_LIST_FIELDS.get(scope, ()):
            if not all(isinstance(item, dict) for item in payload[field]):
                raise ValueError(f'Expected objects in {scope}.{field}')
        if scope == 'manualDeals':
            if not all(isinstance(item, str) for item in payload['headers']):
                raise ValueError('Expected strings in manualDeals.headers')
            if not all(isinstance(row, list) and all(isinstance(cell, str) for cell in row)
                       for row in payload['rows']):
                raise ValueError('Expected rows of strings in manualDeals.rows')
        if scope == 'finance' and not all(isinstance(item, str) for item in payload['categories']):
            raise ValueError('Expected strings in finance.categories')
        if scope == 'messages' and not all(isinstance(item, str) for item in payload['quickReplyTemplates']):
            raise ValueError('Expected strings in messages.quickReplyTemplates')
    return payloads


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('file', help='JSON object mapping scopes to snapshot payloads')
    parser.add_argument(
        '--database-url',
        default=os.getenv('DATABASE_URL', 'postgresql+psycopg://crm:crm@localhost:5432/crm'),
    )
    args = parser.parse_args()
    try:
        with open(args.file, encoding='utf-8') as source:
            payloads = validate_payloads(json.load(source))
    except (OSError, ValueError) as error:
        parser.error(str(error))

    # Import the database driver only after the file has passed validation.
    from sqlalchemy import create_engine, text

    engine = create_engine(args.database_url)
    with engine.begin() as connection:
        connection.execute(text(
            'create table if not exists crm_revisions '
            '(scope text primary key, revision integer not null default 0)'))
        for scope, payload in payloads.items():
            result = connection.execute(
                text('insert into crm_snapshots(scope,payload,revision) '
                     'values (:scope,:payload,1) on conflict(scope) do nothing'),
                {'scope': scope, 'payload': json.dumps(payload, ensure_ascii=False)},
            )
            if not result.rowcount:
                # Raising inside the transaction also rolls back earlier inserts.
                raise RuntimeError(f'Snapshot already exists: {scope}; import aborted')
            canonical = REVISION_SCOPES.get(scope, scope)
            connection.execute(
                text('insert into crm_revisions(scope,revision) values (:scope,1) '
                     'on conflict(scope) do update set revision=greatest(crm_revisions.revision,1)'),
                {'scope': canonical},
            )
    print(f'Imported {len(payloads)} scopes; verify completeness separately.')


if __name__ == '__main__':
    main()
