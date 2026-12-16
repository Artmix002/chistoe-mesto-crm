"""Safety checks that do not need PostgreSQL, network access or API packages."""
import base64
import copy
import hashlib
import importlib.util
import io
import json
import re
import sys
import tempfile
import time
import types
import unittest
from contextlib import contextmanager
from pathlib import Path
from unittest.mock import patch

from backend.vps_api import import_export
from backend.vps_api.import_export import validate_payloads

ALL_AREAS = (
    'dashboard', 'clients', 'deals', 'calendar', 'finance', 'stock',
    'settings', 'messages', 'bot', 'integrations', 'backup',
)


def _owner():
    return {'id': 'owner', 'name': 'Владелец', 'role': 'Владелец',
            'active': True, 'permissions': {area: 'edit' for area in ALL_AREAS}}


def _legacy_pin_hash(pin='1234'):
    salt = 'testsalt'
    return f'{salt}:{hashlib.sha256(f"{salt}:{pin}".encode()).hexdigest()}'


class _FastAPI:
    def __init__(self, **kwargs):
        pass

    def on_event(self, *args):
        return lambda function: function

    def get(self, *args):
        return lambda function: function

    def post(self, *args):
        return lambda function: function

    def websocket(self, *args, **kwargs):
        return lambda function: function

    def api_route(self, *args, **kwargs):
        return lambda function: function


class _HTTPException(Exception):
    def __init__(self, status_code, detail=None):
        self.status_code = status_code
        self.detail = detail
        super().__init__(detail or str(status_code))


class _Response:
    """Minimal stand-in for fastapi.Response: keeps content for assertions."""

    def __init__(self, content=None, media_type=None, status_code=200, headers=None):
        self.content = content
        self.media_type = media_type
        self.status_code = status_code
        self.headers = headers or {}


class _MappingRows:
    def __init__(self, rows):
        self._rows = rows

    def first(self):
        return self._rows[0] if self._rows else None

    def __iter__(self):
        return iter(self._rows)


class _Rows:
    def __init__(self, rows):
        self._rows = rows

    def mappings(self):
        return _MappingRows(self._rows)


class _Result:
    def __init__(self, value, rowcount=1):
        self.value = value
        self.rowcount = rowcount

    def scalar(self):
        return self.value


class _Connection:
    """Minimal stateful PostgreSQL stand-in for the operations under test."""

    def __init__(self, user_id, user=None, changes=None, snapshots=None,
                 revisions=None, sheets=None, pin_hash=None,
                 session_expired=False, config=None):
        self.user_id = user_id
        self.user = user
        self.changes = changes if changes is not None else {}
        self.snapshots = snapshots if snapshots is not None else {}
        self.revisions = revisions if revisions is not None else {}
        self.sheets = sheets if sheets is not None else {}
        self.config = config if config is not None else {}
        self.catalog_rows = {}
        self.pin_hash = pin_hash if pin_hash is not None else _legacy_pin_hash()
        self.failures = {}
        self.session_expired = session_expired
        self.sessions = set()
        self.executed = []

    def execute(self, statement, params=None):
        sql = statement.strip()
        params = params or {}
        self.executed.append((sql, params))
        if sql.startswith('select user_id from crm_sessions'):
            return _Result(None if self.session_expired else self.user_id)
        if sql.startswith('select 1 from crm_login_failures'):
            state = self.failures.get(params['id'], {})
            locked = state.get('locked_until')
            return _Result(1 if locked and locked > time.time() else None)
        if sql.startswith('select pin_hash from crm_users'):
            return _Result(self.pin_hash)
        if sql.startswith('insert into crm_login_failures'):
            state = self.failures.setdefault(params['id'], {'attempts': 0, 'locked_until': None})
            state['attempts'] += 1
            return _Result(None)
        if sql.startswith('select attempts from crm_login_failures'):
            return _Result(self.failures.get(params['id'], {}).get('attempts', 0))
        if sql.startswith('update crm_login_failures'):
            state = self.failures.setdefault(params['id'], {'attempts': 0, 'locked_until': None})
            state['attempts'] = 0
            state['locked_until'] = time.time() + 300
            return _Result(None)
        if sql.startswith('delete from crm_login_failures'):
            self.failures.pop(params['id'], None)
            return _Result(None)
        if sql.startswith('insert into crm_sessions'):
            self.sessions.add(params['t'])
            return _Result(None)
        if sql.startswith('delete from crm_sessions'):
            self.sessions.clear()
            return _Result(None)
        if sql.startswith('select 1'):
            return _Result(1)
        if sql.startswith('select id,name,role,active,permissions,payout_percent from crm_users where id=:id'):
            return _Rows([self.user] if self.user else [])
        if sql.startswith('select payload from crm_changes where id'):
            return _Result(self.changes.get(params['id']))
        if sql.startswith('insert into crm_changes'):
            if params['id'] in self.changes:
                return _Result(None, rowcount=0)
            self.changes[params['id']] = json.loads(params['payload'])
            return _Result(None)
        if sql.startswith('insert into crm_revisions'):
            self.revisions.setdefault(params['scope'], 0)
            return _Result(None)
        if sql.startswith('select revision from crm_revisions'):
            return _Result(self.revisions.get(params['scope'], 0))
        if sql.startswith('update crm_revisions'):
            self.revisions[params['scope']] = params['revision']
            return _Result(None)
        if sql.startswith('insert into crm_snapshots'):
            self.snapshots[params['scope']] = {
                'payload': json.loads(params['payload']),
                'revision': params['revision'],
            }
            return _Result(None)
        if sql.startswith('select scope,payload from crm_snapshots'):
            return _Rows([{'scope': scope, 'payload': value['payload']}
                          for scope, value in self.snapshots.items()])
        if sql.startswith('select scope,revision from crm_snapshots'):
            return _Rows([{'scope': scope, 'revision': value['revision']}
                          for scope, value in self.snapshots.items()])
        if sql.startswith('select scope,revision from crm_revisions'):
            return _Rows([{'scope': scope, 'revision': revision}
                          for scope, revision in self.revisions.items()])
        if sql.startswith('insert into crm_record_history'):
            return _Result(None)
        if sql.startswith('insert into crm_snapshot_history'):
            return _Result(None)
        if sql.startswith('select payload from crm_snapshot_history'):
            return _Result(None)
        if sql.startswith('select payload from crm_snapshots'):
            match = re.search(r"scope='([^']+)'", sql)
            scope = params.get('scope') or (match.group(1) if match else None)
            if scope and scope in self.snapshots:
                return _Result(self.snapshots[scope]['payload'])
            return _Result(None)
        if sql.startswith('select rows from crm_sheets'):
            name = params['name']
            return _Rows([{'rows': self.sheets[name]}] if name in self.sheets else [])
        if sql.startswith('insert into crm_sheets'):
            self.sheets[params['name']] = json.loads(params['rows'])
            return _Result(None)
        if sql.startswith('select fields from crm_avito_catalog'):
            return _Result(self.catalog_rows.get(params['slug']))
        if sql.startswith('insert into crm_avito_catalog'):
            self.catalog_rows[params['slug']] = json.loads(params['fields'])
            return _Result(None)
        if sql.startswith('select count(*) from crm_avito_catalog'):
            return _Result(len(self.catalog_rows))
        if sql.startswith('delete from crm_avito_catalog'):
            return _Result(None)
        if sql.startswith('select payload from crm_configuration'):
            if not self.config:
                return _Result(None)
            return _Result(json.dumps(self.config, ensure_ascii=False))
        if sql.startswith('insert into crm_configuration'):
            merged = dict(self.config)
            incoming = json.loads(params['payload'])
            merged.update(incoming)
            self.config = merged
            return _Result(None)
        raise AssertionError(f'Unexpected database query: {sql}')


class _Engine:
    def __init__(self, connection):
        self.connection = connection

    @contextmanager
    def connect(self):
        yield self.connection

    @contextmanager
    def begin(self):
        yield self.connection


def _load_api():
    fastapi = types.ModuleType('fastapi')
    fastapi.FastAPI = _FastAPI
    fastapi.HTTPException = _HTTPException
    fastapi.Response = _Response
    fastapi.WebSocket = object
    fastapi.WebSocketDisconnect = type('WebSocketDisconnect', (Exception,), {})
    fastapi_responses = types.ModuleType('fastapi.responses')
    fastapi_responses.FileResponse = object
    pydantic = types.ModuleType('pydantic')
    pydantic.BaseModel = object
    sqlalchemy = types.ModuleType('sqlalchemy')
    sqlalchemy.create_engine = lambda *args, **kwargs: None
    sqlalchemy.text = lambda statement: statement
    spec = importlib.util.spec_from_file_location('backend.vps_api.crm_vps_api', Path(__file__).with_name('main.py'))
    module = importlib.util.module_from_spec(spec)
    with patch.dict(sys.modules, fastapi=fastapi, pydantic=pydantic, sqlalchemy=sqlalchemy,
                    **{'fastapi.responses': fastapi_responses}):
        spec.loader.exec_module(module)
    return module


def _api(connection):
    api = _load_api()
    api.engine = _Engine(connection)
    return api


def _snapshot(scope, **fields):
    payload = {'schemaVersion': 3, 'kind': 'snapshot', 'scope': scope}
    payload.update(fields)
    return payload


def _change(change_id='change-1', scope='clients', **fields):
    payload = _snapshot(scope, **fields)
    return {'id': change_id, 'payload': payload}


class ConfigurationMigrationSafetyTest(unittest.TestCase):
    def test_unsupported_migration_returns_error_without_saving_secrets(self):
        api = _api(_Connection('owner', _owner()))
        response = api.api({
            'operation': 'migrateConfiguration',
            'sessionToken': 'test-session',
            'configuration': {'calendarRefreshToken': 'test-secret'},
        })
        self.assertTrue(response.get('error'))
        self.assertNotIn('configuration', response)
        self.assertNotIn('test-secret', str(response))

    def test_migration_requires_authenticated_session(self):
        api = _api(_Connection(None))
        response = api.api({'operation': 'migrateConfiguration', 'sessionToken': 'invalid'})
        self.assertEqual(response.get('errorCode'), 'AUTH_REQUIRED')


class AuthenticationTest(unittest.TestCase):
    def test_inactive_user_cannot_use_an_existing_session(self):
        user = {**_owner(), 'active': False}
        api = _api(_Connection('owner', user))
        response = api.api({'operation': 'readWorkspace', 'sessionToken': 'test-session'})
        self.assertEqual(response.get('errorCode'), 'AUTH_REQUIRED')

    def test_unknown_operation_is_rejected(self):
        api = _api(_Connection('owner', _owner()))
        response = api.api({'operation': 'readMagic', 'sessionToken': 'test-session'})
        self.assertEqual(response.get('errorCode'), 'UNSUPPORTED_OPERATION')


class LoginSecurityTest(unittest.TestCase):
    def _login(self, connection, pin):
        return _api(connection).api({'operation': 'login', 'userId': 'owner', 'pin': pin})

    def test_correct_pin_starts_a_session(self):
        connection = _Connection('owner', _owner())
        response = self._login(connection, '1234')
        self.assertIn('sessionToken', response)
        self.assertIn(response['sessionToken'], connection.sessions)
        self.assertEqual(connection.failures, {})

    def test_legacy_hash_is_still_accepted(self):
        connection = _Connection('owner', _owner(), pin_hash=_legacy_pin_hash())
        self.assertIn('sessionToken', self._login(connection, '1234'))

    def test_pbkdf2_hash_is_accepted_and_wrong_pin_rejected(self):
        api = _load_api()
        connection = _Connection('owner', _owner(), pin_hash=api.hash_pin('1234'))
        self.assertIn('sessionToken', self._login(connection, '1234'))
        self.assertEqual(self._login(connection, '0000').get('error'), 'Неверный PIN')

    def test_five_wrong_attempts_lock_even_the_correct_pin(self):
        connection = _Connection('owner', _owner())
        for _ in range(4):
            self.assertEqual(self._login(connection, '0000').get('error'), 'Неверный PIN')
        self.assertEqual(self._login(connection, '0000').get('errorCode'), 'PIN_LOCKED')
        locked = self._login(connection, '1234')
        self.assertEqual(locked.get('errorCode'), 'PIN_LOCKED')
        self.assertNotIn('sessionToken', locked)

    def test_lockout_expires_and_correct_pin_works_again(self):
        connection = _Connection('owner', _owner())
        connection.failures['owner'] = {'attempts': 0, 'locked_until': time.time() - 1}
        self.assertIn('sessionToken', self._login(connection, '1234'))

    def test_expired_session_is_rejected(self):
        connection = _Connection('owner', _owner(), session_expired=True)
        response = _api(connection).api({
            'operation': 'readWorkspace', 'sessionToken': 'test-session'})
        self.assertEqual(response.get('errorCode'), 'AUTH_REQUIRED')


class HealthCheckTest(unittest.TestCase):
    def test_health_ok_when_database_responds(self):
        api = _api(_Connection(None))
        self.assertEqual(api.health(), {'ok': True, 'schemaVersion': 3})

    def test_health_fails_closed_when_database_is_down(self):
        api = _load_api()

        class FailingEngine:
            @contextmanager
            def begin(self):
                raise RuntimeError('database down')
                yield  # pragma: no cover

        api.engine = FailingEngine()
        with self.assertRaises(api.HTTPException) as caught:
            api.health()
        self.assertEqual(caught.exception.status_code, 503)


class ImportValidationTest(unittest.TestCase):
    def test_rejects_normal_local_backup_instead_of_silently_skipping_lists(self):
        with self.assertRaises(ValueError):
            validate_payloads({'clients': [{'id': 'test'}], 'settings': {}})

    def test_rejects_wrong_scope_and_schema(self):
        for payload in (
            {'schemaVersion': 3, 'kind': 'snapshot', 'scope': 'stock'},
            {'schemaVersion': 2, 'kind': 'snapshot', 'scope': 'clients'},
            {'schemaVersion': 3.0, 'kind': 'snapshot', 'scope': 'clients'},
            {'schemaVersion': 3, 'kind': 'other', 'scope': 'clients'},
        ):
            with self.subTest(payload=payload), self.assertRaises(ValueError):
                validate_payloads({'clients': payload})

    def test_accepts_snapshot_envelope(self):
        payloads = {'clients': {'schemaVersion': 3, 'kind': 'snapshot',
                                'scope': 'clients', 'data': []}}
        self.assertIs(validate_payloads(payloads), payloads)

    def test_rejects_missing_and_wrong_type_data_fields(self):
        envelope = {'schemaVersion': 3, 'kind': 'snapshot', 'scope': 'clients'}
        for value in ({}, {'data': None}, {'data': {}}, {'data': ['not an object']}):
            with self.subTest(value=value), self.assertRaises(ValueError):
                validate_payloads({'clients': {**envelope, **value}})

    def test_accepts_basic_shape_for_every_supported_scope(self):
        examples = {
            'clients': {'data': [{}]},
            'stock': {'items': [{}], 'movements': [{}]},
            'products': {'items': [{}]},
            'manualDeals': {'headers': ['Дата'], 'rows': [['2026-01-01']]},
            'finance': {'transactions': [{}], 'closedPeriods': [{}], 'categories': ['Доход']},
            'appointments': {'events': [{}]},
            'serviceCatalog': {'items': [{}]},
            'workspace': {'notes': [{}], 'revenuePlans': [{}], 'settings': {}},
            'dashboardNotes': {'notes': [{}]},
            'revenuePlans': {'revenuePlans': [{}]},
            'knowledgeBase': {'content': 'example', 'versions': [{}]},
            'messages': {'quickReplyTemplates': ['ok'], 'assignees': {}, 'tags': {},
                         'pendingMessages': [{}], 'vkAppointmentMessageIds': {}},
            'auditOnly': {'entries': [{}]},
        }
        payloads = {scope: {'schemaVersion': 3, 'kind': 'snapshot', 'scope': scope, **fields}
                    for scope, fields in examples.items()}
        self.assertIs(validate_payloads(payloads), payloads)

    def test_rejects_invalid_nested_deal_rows(self):
        payload = {'schemaVersion': 3, 'kind': 'snapshot', 'scope': 'manualDeals',
                   'headers': ['Дата'], 'rows': [['ok', None]]}
        with self.assertRaises(ValueError):
            validate_payloads({'manualDeals': payload})

    def test_rejects_empty_and_unknown_scopes(self):
        for payloads in ({}, {'settings': {}}):
            with self.subTest(payloads=payloads), self.assertRaises(ValueError):
                validate_payloads(payloads)

    def test_existing_snapshot_aborts_the_whole_transaction(self):
        class Connection:
            def execute(self, statement, params=None):
                if params is None:
                    return types.SimpleNamespace(rowcount=1)
                return types.SimpleNamespace(rowcount=0 if params['scope'] == 'stock' else 1)

        class Engine:
            rolled_back = False
            committed = False

            @contextmanager
            def begin(self):
                try:
                    yield Connection()
                except Exception:
                    self.rolled_back = True
                    raise
                else:
                    self.committed = True

        engine = Engine()
        sqlalchemy = types.ModuleType('sqlalchemy')
        sqlalchemy.create_engine = lambda *args, **kwargs: engine
        sqlalchemy.text = lambda statement: statement
        with tempfile.TemporaryDirectory() as folder:
            source = Path(folder) / 'test.json'
            source.write_text(
                '{"clients":{"schemaVersion":3,"kind":"snapshot","scope":"clients","data":[]},'
                '"stock":{"schemaVersion":3,"kind":"snapshot","scope":"stock","items":[],"movements":[]}}',
                encoding='utf-8',
            )
            with patch.dict(sys.modules, sqlalchemy=sqlalchemy), \
                    patch.object(sys, 'argv', ['import_export.py', str(source)]), \
                    self.assertRaisesRegex(RuntimeError, 'Snapshot already exists'):
                import_export.main()
        self.assertTrue(engine.rolled_back)
        self.assertFalse(engine.committed)


class KnowledgeWorkspaceProjectionTest(unittest.TestCase):
    def test_missing_scope_adds_no_keys_and_never_clears_local_data(self):
        api = _load_api()
        self.assertEqual(api.project_knowledge({}, _owner()), {})

    def test_valid_snapshot_uses_list_shape_expected_by_client(self):
        api = _load_api()
        values = {'knowledgeBase': _snapshot('knowledgeBase', content='Правила бота', versions=[{'id': 'v1'}])}
        before = copy.deepcopy(values)
        projected = api.project_knowledge(values, _owner())
        self.assertEqual(projected['knowledge'],
                         [{'id': 'knowledge-base', 'content': 'Правила бота'}])
        self.assertEqual(projected['knowledgeVersions'], [{'id': 'v1'}])
        self.assertEqual(values, before)

    def test_empty_content_and_versions_remain_a_valid_projection(self):
        api = _load_api()
        projected = api.project_knowledge(
            {'knowledgeBase': _snapshot('knowledgeBase', content='', versions=[])}, _owner())
        self.assertEqual(projected['knowledge'],
                         [{'id': 'knowledge-base', 'content': ''}])
        self.assertEqual(projected['knowledgeVersions'], [])

    def test_malformed_snapshots_are_rejected_not_treated_as_empty(self):
        api = _load_api()
        invalid = [
            'not an object',
            _snapshot('knowledgeBase', content='x', versions=[], schemaVersion=2),
            _snapshot('knowledgeBase', content='x', versions=[], schemaVersion=3.0),
            _snapshot('knowledgeBase', content='x', versions=[], kind='other'),
            _snapshot('clients', content='x', versions=[]),
            _snapshot('knowledgeBase', content=None, versions=[]),
            _snapshot('knowledgeBase', content='x', versions=['v1']),
        ]
        for payload in invalid:
            with self.subTest(payload=payload), self.assertRaises(ValueError):
                api.project_knowledge({'knowledgeBase': payload}, _owner())

    def test_user_without_bot_permission_does_not_receive_knowledge(self):
        api = _load_api()
        user = {**_owner(), 'role': 'Мастер', 'permissions': {'calendar': 'view'}}
        values = {'knowledgeBase': _snapshot('knowledgeBase', content='x', versions=[])}
        self.assertEqual(api.project_knowledge(values, user), {})

    def _read(self, snapshots, user=None):
        connection = _Connection('owner', user or _owner(), snapshots=snapshots)
        return _api(connection).api({'operation': 'readWorkspace', 'sessionToken': 'test-session'})

    def test_read_workspace_returns_projected_knowledge(self):
        response = self._read({'knowledgeBase': {'payload': _snapshot('knowledgeBase', content='Правила бота', versions=[]), 'revision': 1}})
        self.assertNotIn('error', response)
        self.assertIsInstance(response['workspace']['knowledge'], list)
        self.assertEqual(response['workspace']['knowledge'][0]['content'], 'Правила бота')

    def test_read_workspace_omits_absent_scopes_instead_of_emptying_them(self):
        response = self._read({'clients': {'payload': _snapshot('clients', data=[{'id': 'c1'}]), 'revision': 1}})
        workspace = response['workspace']
        self.assertEqual(workspace['clients'], [{'id': 'c1'}])
        for key in ('stockItems', 'stockMovements', 'transactions', 'notes',
                    'revenuePlans', 'messageSettings', 'knowledge'):
            self.assertNotIn(key, workspace)

    def test_read_workspace_projects_finance_and_message_settings(self):
        snapshots = {
            'finance': {'payload': _snapshot('finance', transactions=[], closedPeriods=[], categories=['Доход']), 'revision': 1},
            'messages': {'payload': _snapshot('messages', quickReplyTemplates=['ok'], assignees={}, tags={}, pendingMessages=[], vkAppointmentMessageIds={}, vkSummaryMessageId=None), 'revision': 1},
        }
        workspace = self._read(snapshots)['workspace']
        self.assertEqual(workspace['financeSettings'], {'categories': ['Доход']})
        self.assertEqual(workspace['messageSettings']['quickReplyTemplates'], ['ok'])

    def test_read_workspace_fails_whole_response_on_malformed_knowledge(self):
        response = self._read({'knowledgeBase': {'payload': _snapshot('knowledgeBase', content=123, versions=[]), 'revision': 1}})
        self.assertTrue(response.get('error'))
        self.assertNotIn('workspace', response)


class PhotoUploadTest(unittest.TestCase):
    def test_heic_upload_produces_full_size_jpeg(self):
        from PIL import Image
        api = _api(_Connection('owner', _owner()))
        source = Image.new('RGB', (640, 480), (30, 120, 220))
        encoded = io.BytesIO()
        source.save(encoded, format='HEIF', quality=90)
        with tempfile.TemporaryDirectory() as directory:
            api.MEDIA_DIR = directory
            response = api.api({'operation': 'uploadPhoto', 'sessionToken': 'test-session',
                                'dataBase64': base64.b64encode(encoded.getvalue()).decode()})
            self.assertTrue(response.get('url', '').endswith('.jpg'), response)
            with Image.open(Path(directory) / response['url'].split('/')[-1]) as result:
                self.assertEqual(result.format, 'JPEG')
                self.assertEqual(result.size, (640, 480))

    def test_invalid_heic_is_rejected(self):
        api = _api(_Connection('owner', _owner()))
        response = api.api({'operation': 'uploadPhoto', 'sessionToken': 'test-session',
                            'dataBase64': base64.b64encode(b'0000ftypheicbroken').decode()})
        self.assertIn('HEIC', response.get('error', ''))


class SheetStorageTest(unittest.TestCase):
    def _call(self, connection, payload):
        return _api(connection).api({'sessionToken': 'test-session', **payload})

    def test_missing_sheet_is_an_error_not_an_empty_sheet(self):
        response = self._call(_Connection('owner', _owner()), {
            'operation': 'readSheet', 'sheet': 'Август', 'area': 'deals'})
        self.assertEqual(response.get('errorCode'), 'SHEET_NOT_FOUND')

    def test_sheet_names_without_area_use_safe_defaults(self):
        connection = _Connection('owner', _owner(),
                                 sheets={'Август': [['Дата'], ['x']]})
        response = self._call(connection, {'operation': 'readSheet', 'sheet': 'Август'})
        self.assertEqual(response['rows'], [['Дата'], ['x']])

    def test_read_sheet_checks_area_permissions(self):
        accountant = {**_owner(), 'role': 'Бухгалтер',
                      'permissions': {'finance': 'edit', 'dashboard': 'view'}}
        connection = _Connection('owner', accountant,
                                 sheets={'Август': [['Дата']], 'Основное': [['Итог']]})
        denied = self._call(connection, {'operation': 'readSheet', 'sheet': 'Август'})
        self.assertIn('Недостаточно прав', denied.get('error', ''))
        allowed = self._call(connection, {'operation': 'readSheet', 'sheet': 'Основное'})
        self.assertEqual(allowed['rows'], [['Итог']])

    def test_unknown_custom_sheet_requires_explicit_area(self):
        connection = _Connection('owner', _owner(), sheets={'Мой лист': [['x']]})
        response = self._call(connection, {'operation': 'readSheet', 'sheet': 'Мой лист'})
        self.assertEqual(response.get('errorCode'), 'UNSUPPORTED_SHEET')
        allowed = self._call(connection, {
            'operation': 'readSheet', 'sheet': 'Мой лист', 'area': 'deals'})
        self.assertEqual(allowed['rows'], [['x']])

    def test_import_sheets_round_trip(self):
        connection = _Connection('owner', _owner())
        response = self._call(connection, {
            'operation': 'importSheets',
            'sheets': {'Август': {'area': 'deals', 'rows': [['Дата'], ['31.08.2026']]}},
        })
        self.assertTrue(response.get('ok'))
        self.assertEqual(connection.sheets['Август'], [['Дата'], ['31.08.2026']])
        read = self._call(connection, {'operation': 'readSheet', 'sheet': 'Август'})
        self.assertEqual(read['rows'], [['Дата'], ['31.08.2026']])

    def test_import_sheets_rejects_read_only_user_without_writing(self):
        master = {**_owner(), 'role': 'Мастер',
                  'permissions': {'calendar': 'view'}}
        connection = _Connection('owner', master)
        response = self._call(connection, {
            'operation': 'importSheets',
            'sheets': {'Август': {'area': 'deals', 'rows': [['Дата']]}},
        })
        self.assertIn('Недостаточно прав', response.get('error', ''))
        self.assertEqual(connection.sheets, {})

    def test_import_sheets_validates_rows_before_writing(self):
        connection = _Connection('owner', _owner())
        response = self._call(connection, {
            'operation': 'importSheets',
            'sheets': {'Август': {'area': 'deals', 'rows': ['not a row']}},
        })
        self.assertTrue(response.get('error'))
        self.assertEqual(connection.sheets, {})


class MergeItemsTest(unittest.TestCase):
    def test_merges_by_updated_at_and_keeps_other_devices_items(self):
        api = _load_api()
        merged = api.merge_items(
            {'items': [{'id': 'a', 'updatedAt': 1, 'name': 'old'},
                       {'id': 'b', 'updatedAt': 1, 'name': 'keep'}]},
            {'items': [{'id': 'a', 'updatedAt': 2, 'name': 'new'},
                       {'id': 'c', 'updatedAt': 1, 'name': 'added'}],
             'deletedIds': ['b']},
        )
        names = {item['id']: item['name'] for item in merged['items']}
        self.assertEqual(names, {'a': 'new', 'c': 'added'})

    def test_older_incoming_item_does_not_overwrite_newer(self):
        api = _load_api()
        merged = api.merge_items(
            {'items': [{'id': 'a', 'updatedAt': 5, 'name': 'new'}]},
            {'items': [{'id': 'a', 'updatedAt': 1, 'name': 'old'}]},
        )
        self.assertEqual(merged['items'][0]['name'], 'new')


class PushChangesSafetyTest(unittest.TestCase):
    def test_two_clients_create_edit_delete_and_detect_stale_snapshot(self):
        connection = _Connection('owner', _owner())

        def push(change_id, revision, rows):
            return _api(connection).api({
                'operation': 'pushChanges', 'sessionToken': 'test-session',
                'schemaVersion': 3,
                'changes': [_change(change_id, scope='manualDeals',
                                   baseRevision=revision, rows=rows)],
            })

        def read():
            return _api(connection).api({
                'operation': 'readWorkspace', 'sessionToken': 'test-session',
            })

        row = [''] * 22
        row[5], row[21] = '100', 'deal-1'
        self.assertEqual(push('create', 0, [row])['acceptedIds'], ['create'])
        second = read()
        self.assertEqual(second['workspace']['manualDeals'], [row])
        edited = list(row)
        edited[5] = '150'
        self.assertEqual(push('edit', 1, [edited])['acceptedIds'], ['edit'])
        self.assertEqual(push('stale-delete', 1, [])['conflicts'][0]['serverRevision'], 2)
        self.assertEqual(read()['workspace']['manualDeals'], [edited])
        self.assertEqual(push('delete', 2, [])['acceptedIds'], ['delete'])
        self.assertEqual(read()['workspace']['manualDeals'], [])

    def _push(self, changes, user=None, snapshots=None, revisions=None, schema_version=3):
        connection = _Connection('owner', user or _owner(),
                                 snapshots=snapshots, revisions=revisions)
        response = _api(connection).api({
            'operation': 'pushChanges',
            'sessionToken': 'test-session',
            'schemaVersion': schema_version,
            'changes': changes,
        })
        return response, connection

    def test_rejects_unsupported_schema_without_writing(self):
        response, connection = self._push([_change()], schema_version=2)
        self.assertTrue(response.get('error'))
        self.assertEqual(connection.changes, {})
        self.assertEqual(connection.snapshots, {})

    def test_rejects_read_only_user(self):
        user = {**_owner(), 'permissions': {**{a: 'edit' for a in ALL_AREAS}, 'clients': 'view'}}
        response, connection = self._push([_change()], user=user)
        self.assertIn('Недостаточно прав', response.get('error', ''))
        self.assertEqual(connection.changes, {})

    def test_rejects_oversized_batch_instead_of_truncating(self):
        changes = [_change(f'change-{index}') for index in range(21)]
        response, connection = self._push(changes)
        self.assertTrue(response.get('error'))
        self.assertEqual(connection.changes, {})

    def test_accepts_change_and_advances_revision(self):
        response, connection = self._push([_change(data=[])])
        self.assertEqual(response['acceptedIds'], ['change-1'])
        self.assertEqual(response['revisions']['clients'], 1)
        self.assertEqual(connection.snapshots['clients']['revision'], 1)

    def test_identical_retry_is_confirmed_without_duplicate_write(self):
        change = _change(data=[])
        response, connection = self._push([change])
        snapshot_after_first = copy.deepcopy(connection.snapshots)
        response2 = _api(connection).api({
            'operation': 'pushChanges', 'sessionToken': 'test-session',
            'schemaVersion': 3, 'changes': [change],
        })
        self.assertEqual(response2['acceptedIds'], ['change-1'])
        self.assertEqual(connection.snapshots, snapshot_after_first)
        self.assertEqual(connection.revisions['clients'], 1)

    def test_changed_payload_under_sent_id_is_a_conflict_not_a_silent_ack(self):
        connection = _Connection('owner', _owner(),
                                 changes={'change-1': _snapshot('clients', data=[{'id': 'other'}])})
        response = _api(connection).api({
            'operation': 'pushChanges', 'sessionToken': 'test-session',
            'schemaVersion': 3, 'changes': [_change(data=[])],
        })
        self.assertEqual(response['acceptedIds'], [])
        self.assertEqual(response['conflicts'][0]['id'], 'change-1')
        self.assertEqual(connection.snapshots, {})

    def test_stale_base_revision_is_a_conflict(self):
        connection = _Connection('owner', _owner(), revisions={'clients': 2})
        change = _change(data=[])
        change['payload']['baseRevision'] = 1
        response = _api(connection).api({
            'operation': 'pushChanges', 'sessionToken': 'test-session',
            'schemaVersion': 3, 'changes': [change],
        })
        self.assertEqual(response['acceptedIds'], [])
        self.assertEqual(response['conflicts'][0]['serverRevision'], 2)
        self.assertEqual(connection.snapshots, {})

    def test_matching_base_revision_is_accepted(self):
        connection = _Connection('owner', _owner(), revisions={'clients': 2})
        change = _change(data=[])
        change['payload']['baseRevision'] = 2
        response = _api(connection).api({
            'operation': 'pushChanges', 'sessionToken': 'test-session',
            'schemaVersion': 3, 'changes': [change],
        })
        self.assertEqual(response['acceptedIds'], ['change-1'])
        self.assertEqual(connection.revisions['clients'], 3)


class AvitoCatalogSafetyTest(unittest.TestCase):
    """Проверки справочника категорий Авито (дерево + поля)."""

    def _api_with_catalog(self, catalog=None, config=None):
        """Апи с каталогом в crm_configuration.payload['avito_catalog']."""
        payload = {}
        if config is not None:
            payload.update(config)
        if catalog is not None:
            payload['avito_catalog'] = catalog
        connection = _Connection('owner', _owner(), config=payload)
        return _api(connection)

    def test_sync_requires_owner_role(self):
        master = {**_owner(), 'role': 'Мастер', 'permissions': {'calendar': 'view'}}
        api = _api(_Connection('owner', master))
        response = api.api({'operation': 'avitoCatalogSync',
                            'sessionToken': 'test-session',
                            'clientId': 'a', 'clientSecret': 'b'})
        self.assertIn('Недостаточно прав', response.get('error', ''))

    def test_sync_requires_credentials(self):
        api = _api(_Connection('owner', _owner()))
        response = api.api({'operation': 'avitoCatalogSync',
                            'sessionToken': 'test-session'})
        self.assertTrue(response.get('error'))

    def test_read_catalog_returns_empty_when_not_loaded(self):
        api = self._api_with_catalog(config={'other': 1})
        response = api.api({'operation': 'avitoCatalog',
                            'sessionToken': 'test-session'})
        self.assertEqual(response.get('errorCode'), 'AVITO_CATALOG_NOT_READY')

    def test_read_catalog_returns_categories_and_fields_by_slug(self):
        catalog_meta = {
            'updatedAt': 1,
            'categories': [['zapchasti', 'Запчасти'], ['odezhda', 'Одежда']],
            'fieldsCount': 1,
            'errorCount': 0,
        }
        connection = _Connection('owner', _owner(),
                                 config={'avito_catalog': catalog_meta})
        connection.catalog_rows['zapchasti'] = {
            'node': {'name': 'Запчасти'},
            'fields': [{'tag': 'Brend', 'label': 'Бренд'}]}
        api = _api(connection)
        all_response = api.api({'operation': 'avitoCatalog',
                                'sessionToken': 'test-session'})
        self.assertEqual(all_response['categories'],
                         [['zapchasti', 'Запчасти'], ['odezhda', 'Одежда']])
        one = api.api({'operation': 'avitoCatalog', 'sessionToken': 'test-session',
                       'slug': 'zapchasti'})
        self.assertEqual(one['name'], 'Запчасти')
        self.assertEqual(one['fields']['fields'][0]['tag'], 'Brend')

    def test_read_catalog_missing_category(self):
        connection = _Connection('owner', _owner(), config={'avito_catalog': {
            'updatedAt': 1, 'categories': [], 'fieldsCount': 0}})
        api = _api(connection)
        response = api.api({'operation': 'avitoCatalog',
                            'sessionToken': 'test-session',
                            'slug': 'net_takoy'})
        self.assertEqual(response.get('errorCode'), 'AVITO_CATEGORY_NOT_FOUND')

    def test_fetch_catalog_values_loads_values_by_link(self):
        api = _load_api()
        node = {
            'node': {'name': 'Шины'},
            'fields': [
                {'tag': 'Brend', 'label': 'Бренд',
                 'content': [{'field_type': 'select', 'data_type': 'string',
                              'required': True,
                              'values_link_json': 'https://api.avito.ru/link'}]},
                {'tag': 'Simple', 'label': 'Обычное',
                 'content': [{'field_type': 'input', 'data_type': 'string',
                              'required': False,
                              'values': [{'value': 'already'}]}]},
            ],
        }
        catalog_values_response = {'values': [{'value': 'Bosch'}, {'value': 'Michelin'}]}
        # Прямой вызов с моком _avito_api_get_json
        with patch.object(api, '_avito_api_get_json', return_value=catalog_values_response):
            enriched = api._fetch_catalog_values(node, 'token', consumed=0)
        brend_content = enriched['fields'][0]['content'][0]
        self.assertEqual(brend_content['values'],
                         [{'value': 'Bosch'}, {'value': 'Michelin'}])
        # Поле с готовыми значениями не трогаем.
        self.assertEqual(enriched['fields'][1]['content'][0]['values'],
                         [{'value': 'already'}])

    def test_sync_uses_api_and_stores_catalog(self):
        api = _load_api()
        connection = _Connection('owner', _owner())
        api.engine = _Engine(connection)
        tree = {'categories': [{'name': 'Запчасти', 'slug': 'zapchasti',
                                'nested': [{'Группа': [
                                    {'name': 'Шины', 'slug': 'shiny'}]}]}]}
        fields = {'node': {'name': 'Шины'},
                  'fields': [{'tag': 'Brend', 'label': 'Бренд',
                              'content': [{'field_type': 'select',
                                           'data_type': 'string',
                                           'required': True}]}]}
        with patch.object(api, '_avito_api_token', return_value='tk'), \
                patch.object(api, '_avito_api_get_json',
                             side_effect=[tree, fields, fields]), \
                patch.object(api, 'time', _FakeTime()):
            response = api.api({'operation': 'avitoCatalogSync',
                                'sessionToken': 'test-session',
                                'clientId': 'cid', 'clientSecret': 'csec'})
        self.assertTrue(response.get('ok'))
        self.assertEqual(response['categories'], 2)
        self.assertEqual(response['fields'], 2)
        self.assertEqual(response['errorCount'], 0)
        # Поля сохранены построчно, а не одним гигантским JSON.
        self.assertEqual(set(connection.catalog_rows), {'zapchasti', 'shiny'})
        read = api.api({'operation': 'avitoCatalog',
                        'sessionToken': 'test-session', 'slug': 'shiny'})
        self.assertTrue(read.get('ok'))
        self.assertEqual(read['name'], 'Шины')
        self.assertEqual(read['fields']['fields'][0]['tag'], 'Brend')

class _FakeTime:
    def time(self):
        return 1700000000.0

    def sleep(self, _seconds):
        return None


class AvitoFeedSafetyTest(unittest.TestCase):
    """Проверки XML-фида автозагрузки Авито (/avito/feed.xml)."""

    def _feed(self, items=None, domain='shop.example.com'):
        api = _load_api()
        return api.build_avito_feed(items if items is not None else [], domain)

    def _product(self, sku='SKU-1', status='in_stock', category='Автотовары',
                 price=1000, discount=0, override=None, photos=('/media/a.jpg',),
                 name='Полироль авто', sold=False, description=''):
        return {
            'sku': sku,
            'name': name,
            'status': status,
            'sold': sold,
            'category': category,
            'marketplacePrice': price,
            'discountPercent': discount,
            'myPriceOverride': override,
            'photos': list(photos),
            'description': description,
        }

    def test_feed_category_maps_known_and_childrens(self):
        api = _load_api()
        self.assertEqual(api._feed_category('Автотовары', 'x'), 'Запчасти и аксессуары')
        self.assertEqual(api._feed_category('Одежда, обувь, аксессуары', 'x'), 'Одежда, обувь, аксессуары')
        self.assertIsNone(api._feed_category('', 'детская куртка'))
        self.assertIsNone(api._feed_category('Неизвестная', 'обычный товар'))

    def test_feed_price_uses_override_then_discount(self):
        api = _load_api()
        self.assertEqual(api._feed_price(self._product(price=1000, discount=10)), 900)
        self.assertEqual(api._feed_price(self._product(price=1000, discount=10, override=555)), 555)
        self.assertEqual(api._feed_price(self._product(price=0)), 0)

    def test_skips_duplicate_sku(self):
        feed = self._feed([self._product('S1'), self._product('S1')])
        self.assertEqual(feed.count('<Ad>'), 1)

    def test_archives_unavailable_and_keeps_available(self):
        items = [
            self._product('A', status='sold'),
            self._product('B', status='shipped'),
            self._product('C', status='returned'),
            self._product('D', sold=True),
            self._product('E', status='in_stock'),
            self._product('F', status='ready'),
        ]
        feed = self._feed(items)
        self.assertEqual(feed.count('<Ad>'), 6)
        self.assertEqual(feed.count('<DateEnd>2000-01-01</DateEnd>'), 4)
        for sku in ('E', 'F'):
            self.assertIn(f'<Id>{sku}</Id>', feed)

    def test_skips_items_without_sku_name_category_price_photos(self):
        items = [
            self._product(''),
            self._product('A', name=''),
            self._product('B', category='Странная категория'),
            self._product('C', price=0),
            self._product('D', photos=[]),
        ]
        feed = self._feed(items)
        self.assertNotIn('<Ad>', feed)

    def test_feed_includes_absolute_and_relative_photo_urls(self):
        items = [self._product('P1', photos=('/media/x.jpg', 'https://img.avito.st/i/1.jpg'))]
        feed = self._feed(items, domain='shop.example.com')
        self.assertIn('https://shop.example.com/media/x.jpg', feed)
        self.assertIn('https://img.avito.st/i/1.jpg', feed)
        self.assertEqual(feed.count('<Image url='), 2)

    def test_feed_description_appends_sku_when_missing(self):
        feed = self._feed([self._product('SKU-77', description='Описание')])
        self.assertIn('Артикул: SKU-77', feed)

    def test_feed_title_is_clipped_safely(self):
        api = _load_api()
        self.assertEqual(api._clip_value('a' * 60, 50), 'a' * 50)
        self.assertEqual(api._clip_value('короткое', 50), 'короткое')
        # Суррогатная пара не разрывается (эмодзи).
        emoji_title = 'x' * 49 + '😀'
        clipped = api._clip_value(emoji_title, 50)
        self.assertIn('😀', clipped)

    def test_feed_sorts_by_sku_and_closes_ads(self):
        feed = self._feed([self._product('Z1'), self._product('A1')])
        self.assertLess(feed.index('<Id>A1</Id>'), feed.index('<Id>Z1</Id>'))
        self.assertTrue(feed.endswith('</Ads>'))
        self.assertIn('formatVersion="3"', feed)
        self.assertIn('target="Avito.ru"', feed)

    def test_empty_feed_has_ad_shell_only(self):
        feed = self._feed([])
        self.assertNotIn('<Ad>', feed)
        self.assertTrue(feed.endswith('</Ads>'))

    def test_avito_feed_endpoint_reads_products_snapshot(self):
        snapshot = {'items': [self._product('E2')]}
        connection = _Connection('owner', _owner(),
                                 snapshots={'products': {'payload': snapshot, 'revision': 1}})
        api = _api(connection)
        # An unresolved category must not produce a partial, invalid feed.
        with self.assertRaises(api.HTTPException) as caught:
            api.avito_feed()
        self.assertEqual(caught.exception.status_code, 503)

    def test_avito_feed_endpoint_empty_without_snapshot(self):
        api = _api(_Connection('owner', _owner()))
        with self.assertRaises(api.HTTPException) as caught:
            api.avito_feed()
        self.assertEqual(caught.exception.status_code, 503)

    def test_feed_param_skips_items_without_sku_name_category_price_photos(self):
        items = [
            self._product(''),
            self._product('A', name=''),
            self._product('B', category='Странная категория'),
            self._product('C', price=0),
            self._product('D', photos=()),
        ]
        feed = self._feed(items)
        self.assertNotIn('<Ad>', feed)

    def test_feed_params_renders_product_attributes(self):
        catalog = {
            'categories': [['zapchasti', 'Запчасти']],
            'fields': {
                'zapchasti': {
                    'node': {'name': 'Запчасти'},
                    'fields': [
                        {'tag': 'Brend', 'label': 'Бренд',
                         'content': [{'field_type': 'select', 'data_type': 'string',
                                      'required': True,
                                      'values': [{'value': 'Bosch'}]}]},
                        {'tag': 'Model', 'label': 'Модель',
                         'content': [{'field_type': 'input', 'data_type': 'string',
                                      'required': True}]},
                    ],
                },
            },
        }
        product = self._product('SKU-X', photos=('/media/x.jpg',))
        product['attributes'] = {'avito_slug': 'zapchasti',
                                 'Бренд': 'Bosch', 'Модель': 'K-200',
                                 'Лишнее': 'игнорируется'}
        api = _load_api()
        feed = api.build_avito_feed([product], 'shop.ru', catalog=catalog)
        self.assertNotIn('<Params>', feed)
        self.assertIn('<Brend>Bosch</Brend>', feed)
        # Неизвестное поле исключается из фида: его нет в справочнике категории.
        self.assertNotIn('Лишнее', feed)
        self.assertNotIn('avito_slug', feed)

    def test_feed_params_absent_without_catalog(self):
        product = self._product('SKU-Y', photos=('/media/y.jpg',))
        product['attributes'] = {'Бренд': 'Bosch'}
        feed = self._feed([product])
        self.assertNotIn('<Params>', feed)

    def test_feed_checkbox_values_use_avito_options(self):
        api = _load_api()
        product = self._product('S1')
        product['attributes'] = {'avito_slug': 'coat', 'Сезон': 'Зима | Демисезон'}
        catalog = {'fields': {'coat': {'fields': [
            {'tag': 'Season', 'label': 'Сезон', 'content': [
                {'field_type': 'checkbox', 'values': [
                    {'value': 'Зима'}, {'value': 'Демисезон'}]}]}]}}}
        feed = api.build_avito_feed([product], 'shop.ru', catalog=catalog)
        self.assertIn('<Season><Option>Зима</Option><Option>Демисезон</Option></Season>', feed)

    def test_uses_saved_avito_manufacturer(self):
        api = _load_api()
        catalog = {'fields': {'fryer': {'fields': [
            {'tag': 'Vendor', 'label': 'Производитель аэрогрилей', 'content': []}]}}}
        item = self._product('0100', name='Аэрогриль Miteg')
        item['attributes'] = {'avito_slug': 'fryer', 'Производитель аэрогрилей': 'Dreame'}
        self.assertIn('<Vendor>Dreame</Vendor>', api.build_avito_feed([item], 'shop.ru', catalog))

    def test_feed_uses_single_placement_without_promotion_and_resolves_ryazan(self):
        api = _load_api()
        item = self._product('A1')
        item['attributes'] = {'avito_slug': 'x', 'Адрес': 'ул. Лермонтова, 9/2',
                              'Способ размещения': 'Package', 'Услуга продвижения': 'XL'}
        catalog = {'fields': {'x': {'fields': [
            {'tag': 'Address', 'label': 'Адрес'},
            {'tag': 'ListingFee', 'label': 'Способ размещения'},
            {'tag': 'AdStatus', 'label': 'Услуга продвижения'}]}}}
        feed = api.build_avito_feed([item], 'shop.ru', catalog)
        self.assertIn('<Address>Рязань, улица Лермонтова, 9/2</Address>', feed)
        self.assertEqual(feed.count('<ListingFee>Single</ListingFee>'), 1)
        self.assertNotIn('<AdStatus>', feed)

    def test_feed_entries_returns_sku_list_for_badge(self):
        api = _load_api()
        entries = api.feed_entries(
            [self._product('A1'), self._product('B2', status='sold'),
             self._product('C3', photos=())],
            domain='shop.example.com',
        )
        self.assertEqual([entry['sku'] for entry in entries if not entry['sold']], ['A1'])
        self.assertEqual(entries[0]['category'], 'Запчасти и аксессуары')
        self.assertIn('https://shop.example.com/media/a.jpg', entries[0]['urls'])

    def test_partial_sale_keeps_ad_live_regardless_of_row_order(self):
        stock = {**self._product('A'), 'quantity': 4}
        sold = {**self._product('A', status='sold'), 'quantity': 1}
        for rows in ([sold, stock], [stock, sold]):
            feed = self._feed(rows)
            self.assertEqual(feed.count('<Ad>'), 1)
            self.assertNotIn('<DateEnd>', feed)

    def test_zero_quantity_archives(self):
        self.assertIn('<DateEnd>2000-01-01</DateEnd>', self._feed([{**self._product(), 'quantity': 0}]))

    def test_pending_order_last_unit_archives_and_cancel_restores(self):
        api = _load_api()
        item = {**self._product('A'), 'quantity': 1}
        order = {'id': 'o', 'number': 7, 'source': 'avito', 'status': 'new', 'article': 'A', 'quantity': 1}
        self.assertIn('<DateEnd>', api.build_avito_feed([item], 'shop.ru', orders=[order]))
        self.assertNotIn('<DateEnd>', api.build_avito_feed([item], 'shop.ru', orders=[{**order, 'status': 'cancelled'}]))

    def test_sale_price_matches_display_even_with_override(self):
        api = _load_api()
        item = {**self._product(price=1000, override=900), 'salePercent': 20, 'saleBasePrice': 1000}
        self.assertIn('<Price>800</Price>', api.build_avito_feed([item], 'shop.ru'))

    def test_avito_feed_skus_operation(self):
        snapshot = {'items': [self._product('E2'), self._product('S9', status='sold')]}
        connection = _Connection('owner', _owner(),
                                 snapshots={'products': {'payload': snapshot, 'revision': 1}})
        api = _api(connection)
        response = api.api({'operation': 'avitoFeedSkus', 'sessionToken': 'test-session'})
        self.assertEqual(response['skus'], ['E2'])

    def test_avito_feed_skus_requires_stock_view(self):
        viewer = {**_owner(), 'permissions': {**{a: 'edit' for a in ALL_AREAS}, 'stock': 'hidden'}}
        api = _api(_Connection('owner', viewer))
        response = api.api({'operation': 'avitoFeedSkus', 'sessionToken': 'test-session'})
        self.assertIn('Недостаточно прав', response.get('error', ''))
        self.assertNotIn('skus', response)


if __name__ == '__main__':
    unittest.main()
