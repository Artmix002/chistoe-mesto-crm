"""Opt-in integration test. Use a fresh, disposable local crm_test_* database."""
import os
import unittest
from unittest.mock import patch


@unittest.skipUnless(os.getenv('CRM_TEST_DATABASE_URL'), 'No disposable PostgreSQL configured')
class PostgresIntegrationTest(unittest.TestCase):
    def test_api_startup_profiles_and_two_clients(self):
        from sqlalchemy import create_engine, text
        from sqlalchemy.engine import make_url

        url = make_url(os.environ['CRM_TEST_DATABASE_URL'])
        if url.host not in ('localhost', '127.0.0.1') or not (url.database or '').startswith('crm_test_'):
            self.fail('Integration tests require a local crm_test_* database')
        check = create_engine(url)
        try:
            with check.connect() as connection:
                exists = connection.execute(text("select to_regclass('public.crm_users')")).scalar()
                if exists is not None:
                    self.fail('Integration tests require a fresh database')
        finally:
            check.dispose()

        with patch.dict(os.environ, {'DATABASE_URL': str(url.render_as_string(hide_password=False)),
                                     'CRM_OWNER_PIN': '1111'}):
            from backend.vps_api import main
            from fastapi.testclient import TestClient

            if main.engine.url != url:
                self.fail('API was imported with a different database URL')
            with TestClient(main.app) as client:
                def call(operation, **fields):
                    response = client.post('/', json={'operation': operation, **fields})
                    response.raise_for_status()
                    result = response.json()
                    self.assertNotIn('error', result, result)
                    return result

                token = call('login', userId='owner', pin='1111')['sessionToken']
                users = call('saveUser', sessionToken=token, user={
                    'id': 'test-worker', 'name': 'Егор', 'role': 'Сотрудник',
                    'active': True, 'pin': '2222', 'payoutPercent': 25,
                    'permissions': {'deals': 'edit'},
                })['users']
                self.assertEqual(next(u for u in users if u['id'] == 'test-worker')['payoutPercent'], 25)
                second = call('login', userId='test-worker', pin='2222')['sessionToken']
                row = [''] * 22
                row[5], row[21] = '100', 'deal-test'

                def push(change_id, revision, rows):
                    return call('pushChanges', sessionToken=token, schemaVersion=3, changes=[{
                        'id': change_id, 'payload': {'schemaVersion': 3, 'kind': 'snapshot',
                            'scope': 'manualDeals', 'baseRevision': revision, 'rows': rows}
                    }])

                self.assertEqual(push('create', 0, [row])['acceptedIds'], ['create'])
                self.assertEqual(call('readWorkspace', sessionToken=second)['workspace']['manualDeals'], [row])
                edited = list(row)
                edited[5] = '150'
                self.assertEqual(push('edit', 1, [edited])['acceptedIds'], ['edit'])
                self.assertEqual(push('stale', 1, [])['conflicts'][0]['serverRevision'], 2)
                self.assertEqual(push('delete', 2, [])['acceptedIds'], ['delete'])
                self.assertEqual(call('readWorkspace', sessionToken=second)['workspace']['manualDeals'], [])
            main.engine.dispose()


if __name__ == '__main__':
    unittest.main()
