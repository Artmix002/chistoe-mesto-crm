import io
import json
import os
import tempfile
import unittest
from unittest.mock import patch
from backend.vps_api.avito_inventory import aggregate_products, project_available, stock_report, expenses_by_sku, AvitoClient, AvitoError
from backend.vps_api.avito_service import AvitoService


def product(sku='0042', quantity=4, status='in_stock', **extra):
    return {'id': 'p', 'sku': sku, 'quantity': quantity, 'status': status, 'avitoItemId': '8459493478', **extra}


def remote(quantity=4):
    return {8459493478: {'item_id': 8459493478, 'quantity': quantity, 'is_unlimited': False, 'is_multiple': True, 'is_out_of_stock': quantity == 0}}


class InventoryTest(unittest.TestCase):
    def test_partial_sale_order_independent(self):
        stock, sold = product(), product(quantity=1, status='sold', sold=True, id='s')
        for rows in [[sold, stock], [stock, sold]]:
            self.assertEqual(aggregate_products(rows)['0042']['quantity'], 4)

    def test_invalid_and_negative_quantity_not_sellable(self):
        for qty in [0, -1, 'bad', float('nan'), float('inf')]:
            self.assertEqual(aggregate_products([product(quantity=qty)])['0042']['quantity'], 0)

    def test_duplicate_listing_links_are_errors(self):
        rows = [product(), product('0050', id='q')]
        self.assertTrue(all(g['error'] for g in aggregate_products(rows).values()))
        rows = [product(), product(avitoItemId='8459493479', id='q')]
        self.assertIsNotNone(aggregate_products(rows)['0042']['error'])

    def test_missing_response_is_unknown_not_zero(self):
        row = stock_report([product()], [], {}, {})[0]
        self.assertIsNone(row['avitoQuantity'])
        self.assertEqual(row['status'], 'error')

    def test_paid_order_occupies_quantity_once(self):
        order = {'id': 'o', 'number': 700000, 'source': 'avito', 'status': 'new', 'article': '0042', 'quantity': 1}
        self.assertEqual(project_available([product()], [order, dict(order)])['0042']['quantity'], 3)
        for status in ['done', 'cancelled']:
            self.assertEqual(project_available([product()], [dict(order, status=status)])['0042']['quantity'], 4)

    def test_split_shipped_row_not_subtracted_twice(self):
        rows = [product(quantity=3), product(quantity=1, status='shipped', id='shipped')]
        order = {'id': 'o', 'source': 'avito', 'status': 'shipped', 'quantity': 1, 'article': '0042', 'productId': 'p', 'inventoryProductId': 'shipped'}
        self.assertEqual(project_available(rows, [order])['0042']['quantity'], 3)

    def test_unsupported_fractional_quantity_blocks_api(self):
        row = stock_report([product(quantity=1.5)], [], remote(), {})[0]
        self.assertEqual(row['status'], 'error')


class ExpenseBindingTest(unittest.TestCase):
    def analytics(self):
        return {'items': {'8459493478': {'allSpending': 5000, 'spending': 4800, 'spendingBonus': 200, 'commission': 1000}},
                'period': {'from': '2026-02-27', 'to': '2026-11-23'}, 'checkedAt': 1000}

    def test_sku_split_copies_one_total_not_sum_and_never_adds_commission_again(self):
        rows = [product(), product(quantity=1, status='sold', id='sold')]
        result = expenses_by_sku(rows, [], self.analytics(), '42')
        self.assertEqual(list(result), ['0042'])
        self.assertEqual(result['0042']['total'], 5000)
        self.assertEqual(result['0042']['userId'], '42')

    def test_same_listing_on_two_skus_blocks_both_even_if_resolved(self):
        rows = [product(avitoItemId=''), product(sku='0043', avitoItemId='')]
        links = [{'sku': '0042', 'itemId': 8459493478}, {'sku': '0043', 'itemId': 8459493478}]
        self.assertFalse(expenses_by_sku(rows, links, self.analytics(), '42'))

    def test_missing_expenses_unknown_but_real_zero_is_preserved(self):
        a=self.analytics(); a['items']['8459493478']={'commission':100}
        self.assertFalse(expenses_by_sku([product()], [], a, '42'))
        a['items']['8459493478']={'allSpending':0}
        self.assertEqual(expenses_by_sku([product()], [], a, '42')['0042']['total'],0)

    def test_changed_id_does_not_reuse_old_expense(self):
        self.assertFalse(expenses_by_sku([product(avitoItemId='999999999')], [], self.analytics(), '42'))


class ContractTest(unittest.TestCase):
    def client(self, responses):
        calls = []
        def open_(request, timeout):
            calls.append(request)
            return io.BytesIO(json.dumps(responses.pop(0)).encode())
        return AvitoClient('id', 'secret', open_), calls

    def test_identity_verified_before_any_stock_write(self):
        client, calls = self.client([{'access_token': 'secret-token'}, {'id': 2}])
        with self.assertRaisesRegex(AvitoError, 'другому профилю'):
            client.authorize('1')
        self.assertEqual(len(calls), 2)

    def test_empty_stocks_response_not_accepted_as_zero(self):
        client, calls = self.client([{}])
        stocks, errors = client.stocks([8459493478])
        self.assertFalse(stocks)
        self.assertIn(8459493478, errors)
        self.assertEqual(json.loads(calls[0].data)['item_ids'], [8459493478])

    def test_per_item_failure_even_with_http_success(self):
        client, _ = self.client([{'stocks': [{'item_id': 8459493478, 'success': False, 'errors': ['denied']}]}])
        self.assertFalse(client.update_stocks([{'item_id': 8459493478, 'quantity': 3}])[8459493478]['success'])

    def test_v2_kopecks_and_missing_metric(self):
        client, _ = self.client([{'result': {'groupings': [{'id': 8459493478, 'type': 'item', 'metrics': [
            {'slug': 'commission', 'value': 12345}, {'slug': 'views', 'value': 5}]}], 'dataTotalCount': 1}}])
        rows, total = client.analytics_page('1', '2026-11-01', '2026-11-22')
        self.assertEqual(rows['8459493478']['commission'], 123.45)
        self.assertEqual(rows['8459493478']['views'], 5)
        self.assertNotIn('promoSpending', rows['8459493478'])

    def test_live_items_grouping_is_not_silently_discarded(self):
        client, _ = self.client([{'result': {'groupings': [
            {'id': 8459493478, 'type': 'items', 'metrics': [
                {'slug': 'spending', 'value': 10501}]}], 'dataTotalCount': 1}}])
        rows, total = client.analytics_page('1', '2026-11-01', '2026-11-22')
        self.assertEqual(rows['8459493478']['spending'], 105.01)
        self.assertEqual(total, 1)

    def test_unknown_nonempty_statistics_is_an_error(self):
        client, _ = self.client([{'result': {'groupings': [
            {'id': 1, 'type': 'unexpected', 'metrics': []}], 'dataTotalCount': 1}}])
        with self.assertRaisesRegex(AvitoError, 'формат группировки'):
            client.analytics_page('1', '2026-11-01', '2026-11-22')


class ServiceTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.now = 100000
        self.rows, self.orders, self.revision = [product()], [], '1:1'
        self.page_calls, self.puts = [], []
        owner = self
        class Client:
            def __init__(self, *_): pass
            def authorize(self, uid): return {'id': uid}
            def stocks(self, ids): return remote(), {}
            def resolve_ids(self, skus): return {}
            def update_stocks(self, rows): owner.puts.extend(rows); return {}
            def analytics_page(self, uid, start, end, offset):
                owner.page_calls.append(offset)
                return {str(offset): {'commission': 10}}, 1001
        self.service = AvitoService(self.temp.name, lambda: (self.rows, self.orders, self.revision), Client, lambda: self.now)
        self.service.configure('id', 'secret', '1')

    def test_period_uses_moscow_day_after_utc_midnight_boundary(self):
        from datetime import datetime, timezone
        self.now = datetime(2026, 11, 22, 21, 10, tzinfo=timezone.utc).timestamp()
        self.service.tick()
        period = self.service._read('state.json')['analyticsPending']['period']
        self.assertEqual(period, {'from': '2026-02-27', 'to': '2026-11-23'})

    def test_default_no_writes_and_credentials_not_in_status(self):
        self.service.tick()
        self.assertFalse(self.puts)
        text = json.dumps(self.service.status())
        self.assertNotIn('clientSecret', text)
        self.assertNotIn('secret', text)
        self.assertEqual(os.stat(self.temp.name + '/credentials.json').st_mode & 0o777, 0o600)

    def test_pagination_rate_limit_complete_snapshot_only(self):
        self.service.tick()
        self.assertNotIn('analytics', self.service.status())
        self.now += 60
        self.service.tick()
        self.assertEqual(self.page_calls, [0])
        self.now += 1
        self.service.tick()
        self.assertEqual(self.page_calls, [0, 1000])
        self.assertEqual(len(self.service.status()['analytics']['items']), 2)

    def test_repeat_period_replaces_not_adds_expense(self):
        self.service.tick(); self.now += 61; self.service.tick()
        first = self.service.status()['analytics']['items']
        self.now += 901; self.service.tick(); self.now += 61; self.service.tick()
        self.assertEqual(first, self.service.status()['analytics']['items'])

    def test_active_order_prevents_write(self):
        self.rows = [product(quantity=8)]
        self.orders = [{'id': 'o', 'source': 'avito', 'status': 'new', 'article': '0042', 'quantity': 1}]
        with patch.dict(os.environ, AVITO_STOCK_VERIFIED_USER_ID='1'):
            self.service.tick()
        self.assertFalse(self.puts)

    def test_profile_change_clears_old_statistics(self):
        self.service.tick(); self.now += 61; self.service.tick()
        self.service.configure('new-id', 'new-secret', '2')
        self.assertNotIn('analytics', self.service.status())

    def test_auth_error_keeps_old_data_and_backs_off(self):
        self.service.tick()
        class Denied:
            def __init__(self, *_): pass
            def authorize(self, uid): raise AvitoError('HTTP 403', 403)
        self.now += 121
        self.service.client_factory = Denied
        self.service.tick()
        state = self.service.status()
        self.assertEqual(state['stage'], 'error')
        self.assertEqual(state['stockRows'][0]['avitoQuantity'], 4)
        self.assertGreater(state['retryAt'], self.now)


if __name__ == '__main__': unittest.main()

class PermissionsTest(unittest.TestCase):
    def api(self, user):
        from backend.vps_api.test_safety import _api, _Connection
        return _api(_Connection('owner', user))

    def test_staff_cannot_replace_server_credentials(self):
        from backend.vps_api.test_safety import _owner
        user = {**_owner(), 'role': 'Сотрудник'}
        api = self.api(user)
        with patch.object(api.avito_service, 'configure') as configure:
            result = api.api({'operation': 'avitoSyncConfigure', 'sessionToken': 'test-session'})
        self.assertIn('error', result)
        configure.assert_not_called()

    def test_stock_reader_cannot_read_expenses(self):
        from backend.vps_api.test_safety import _owner
        user = _owner()
        user['permissions']['finance'] = 'hidden'
        api = self.api(user)
        with patch.object(api.avito_service, 'status', return_value={'ok': True, 'stockRows': [], 'analytics': {'items': {'1': {'commission': 100}}}, 'expensesBySku': {'0042': {'total': 5000}}}):
            result = api.api({'operation': 'avitoSyncStatus', 'sessionToken': 'test-session'})
        self.assertNotIn('analytics', result)
        self.assertNotIn('expensesBySku', result)

    def test_no_session_cannot_read_stock(self):
        from backend.vps_api.test_safety import _owner
        result = self.api(_owner()).api({'operation': 'avitoSyncStatus'})
        self.assertEqual(result.get('errorCode'), 'AUTH_REQUIRED')
