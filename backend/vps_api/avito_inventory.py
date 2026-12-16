"""Avito contracts and inventory projection. No UI or credentials in snapshots."""
from __future__ import annotations

import math
import re
import json
import time
import urllib.request
import urllib.parse
import urllib.error
from collections import defaultdict
from datetime import date, timedelta

SELLABLE = {'in_stock', 'ready'}
MONEY_METRICS = {'presenceSpending', 'promoSpending', 'commission', 'restSpending',
                 'spending', 'spendingBonus', 'allSpending', 'deliveredItemsPrice',
                 'orderedItemsPrice'}
ANALYTICS_METRICS = ['views', 'contacts', 'favorites', 'presenceSpending',
                     'promoSpending', 'commission', 'restSpending', 'spending',
                     'spendingBonus', 'allSpending', 'deliveredItems',
                     'deliveredItemsPrice', 'orderedItems', 'orderedItemsPrice']


def _quantity(row):
    try:
        value = float(row.get('quantity', 1))  # legacy feeds predate quantity
        return value if math.isfinite(value) and value > 0 else 0
    except (ValueError, TypeError):
        return 0


def available(row):
    return row.get('sold') is not True and (row.get('status') or 'in_stock') in SELLABLE


def aggregate_products(items):
    grouped = defaultdict(list)
    for item in items or []:
        if isinstance(item, dict) and str(item.get('sku') or '').strip():
            grouped[str(item['sku']).strip()].append(item)
    result = {}
    for sku, rows in grouped.items():
        # Prefer an available card for price/photos, then deterministic recency.
        rows.sort(key=lambda r: (not available(r), str(r.get('id') or '')))
        ids = {int(str(r.get('avitoItemId'))) for r in rows
               if re.fullmatch(r'[1-9]\d*', str(r.get('avitoItemId') or ''))}
        result[sku] = {'sku': sku, 'rows': rows,
                       'quantity': sum(_quantity(r) for r in rows if available(r)),
                       'itemId': next(iter(ids)) if len(ids) == 1 else None,
                       'error': 'У артикула несколько ID Авито' if len(ids) > 1 else None}
    by_id = defaultdict(list)
    for sku, group in result.items():
        if group['itemId']:
            by_id[group['itemId']].append(sku)
    for skus in by_id.values():
        if len(skus) > 1:
            for sku in skus:
                result[sku]['error'] = 'Один ID Авито связан с несколькими артикулами'
    return result


class AvitoError(Exception):
    def __init__(self, message, status=None, retry_after=60):
        super().__init__(message)
        self.status = status
        self.retry_after = retry_after


class AvitoClient:
    def __init__(self, client_id, client_secret, opener=urllib.request.urlopen):
        self.client_id, self.client_secret = client_id, client_secret
        self.opener, self.token = opener, None

    def request(self, method, path, body=None, form=False):
        if not path.startswith('/') or path.startswith('//'):
            raise ValueError('Invalid Avito API path')
        data = None if body is None else (urllib.parse.urlencode(body).encode() if form else json.dumps(body).encode())
        headers = {'Content-Type': 'application/x-www-form-urlencoded' if form else 'application/json'}
        if self.token:
            headers['Authorization'] = f'Bearer {self.token}'
        request = urllib.request.Request('https://api.avito.ru' + path, data=data, headers=headers, method=method)
        try:
            with self.opener(request, timeout=35) as response:
                result = json.load(response)
                if not isinstance(result, dict):
                    raise AvitoError('Авито вернул некорректную структуру ответа')
                return result
        except urllib.error.HTTPError as exc:
            # Never expose response bodies, tokens, or request headers.
            raise AvitoError(f'Авито: HTTP {exc.code} ({path.split("?")[0]})', exc.code,
                             int(exc.headers.get('Retry-After', '60')) if str(exc.headers.get('Retry-After', '60')).isdigit() else 60) from None
        except (OSError, ValueError):
            raise AvitoError('Авито: нет корректного ответа сервера') from None

    def authorize(self, expected_user_id):
        data = self.request('POST', '/token', {'grant_type': 'client_credentials',
                            'client_id': self.client_id, 'client_secret': self.client_secret}, form=True)
        self.token = data.get('access_token')
        if not self.token:
            raise AvitoError('Авито не выдал токен')
        profile = self.request('GET', '/core/v1/accounts/self')
        if str(profile.get('id')) != str(expected_user_id):
            raise AvitoError('Ключ API принадлежит другому профилю Авито')
        return profile

    def stocks(self, ids):
        stocks, errors = {}, {}
        for start in range(0, len(ids), 10):
            batch = ids[start:start + 10]
            data = self.request('POST', '/stock-management/1/info', {'item_ids': batch, 'strong_consistency': True})
            rows = data.get('stocks', [])
            if not isinstance(rows, list):
                raise AvitoError('Авито вернул некорректный список остатков')
            for row in rows:
                if not isinstance(row, dict):
                    continue
                item_id = row.get('item_id')
                if item_id in batch and isinstance(row.get('quantity'), int) and not isinstance(row['quantity'], bool) and row['quantity'] >= 0 and all(isinstance(row.get(k), bool) for k in ['is_unlimited', 'is_multiple', 'is_out_of_stock']):
                    stocks[item_id] = row
            for item_id in batch:
                if item_id not in stocks:
                    errors[item_id] = 'Авито не вернул остаток: доступность данных не подтверждена'
            if start + 10 < len(ids):
                time.sleep(.65)
        return stocks, errors

    def resolve_ids(self, skus):
        result = {}
        for start in range(0, len(skus), 50):
            query = urllib.parse.urlencode({'query': '|'.join(skus[start:start + 50])})
            data = self.request('GET', '/autoload/v2/items/avito_ids?' + query)
            for row in data.get('items', []):
                if isinstance(row, dict) and row.get('ad_id') in skus and type(row.get('avito_id')) is int and row['avito_id'] > 0:
                    result[row['ad_id']] = row['avito_id']
        return result

    def update_stocks(self, rows):
        results = {}
        for start in range(0, len(rows), 200):
            batch = rows[start:start + 200]
            data = self.request('PUT', '/stock-management/1/stocks', {'stocks': batch})
            if not isinstance(data.get('stocks'), list):
                raise AvitoError('Авито не вернул результаты записи остатков')
            for row in data.get('stocks', []):
                if isinstance(row, dict) and row.get('item_id') in {x['item_id'] for x in batch}:
                    problems = row.get('errors') or []
                    results[row['item_id']] = {'success': row.get('success') is True and not problems,
                                               'errors': problems if isinstance(problems, list) else [str(problems)]}
            for row in batch:
                results.setdefault(row['item_id'], {'success': False, 'errors': ['В ответе нет результата позиции']})
            if start + 200 < len(rows):
                time.sleep(.65)
        return results

    def analytics_page(self, user_id, date_from, date_to, offset=0):
        data = self.request('POST', f'/stats/v2/accounts/{int(user_id)}/items', {
            'dateFrom': date_from, 'dateTo': date_to, 'grouping': 'item',
            'metrics': ANALYTICS_METRICS, 'limit': 1000, 'offset': offset})
        result = data.get('result')
        if not isinstance(result, dict) or not isinstance(result.get('groupings'), list) or not isinstance(result.get('dataTotalCount'), int):
            raise AvitoError('Авито вернул некорректную статистику')
        metrics = {}
        for group in result['groupings']:
            if group.get('type') not in ('item', 'items') or type(group.get('id')) is not int:
                continue
            values = {}
            for metric in group.get('metrics', []):
                value = metric.get('value')
                if metric.get('slug') in ANALYTICS_METRICS and isinstance(value, (int, float)) and not isinstance(value, bool) and math.isfinite(value):
                    values[metric['slug']] = value / 100 if metric['slug'] in MONEY_METRICS else value
            metrics[str(group['id'])] = values
        if result['groupings'] and not metrics:
            raise AvitoError('Авито вернул неизвестный формат группировки статистики')
        return metrics, result['dataTotalCount']


def stock_report(products, orders, remote, errors):
    """Compare only: missing responses are unknown, never stock=0.

    Writing a positive quantity is deliberately gated separately: info.quantity
    is net of Avito reservations, while the PUT contract is underspecified.
    """
    active_ids, active_skus = set(), set()
    for order in orders or []:
        if not isinstance(order, dict) or order.get('source') != 'avito' or order.get('status') in ('done', 'cancelled', 'canceled'):
            continue
        active_skus.add(str(order.get('article') or '').strip())
        if order.get('productId'):
            active_ids.add(str(order['productId']))
    result = []
    for sku, group in project_available(products, orders).items():
        item_id = group['itemId']
        problem = group['error'] or ('Не указан ID объявления Авито' if not item_id else errors.get(item_id))
        if group['quantity'] != int(group['quantity']) or group['quantity'] > 999999:
            problem = 'Авито принимает целый остаток от 0 до 999999'
        busy = sku in active_skus or any(str(r.get('id')) in active_ids for r in group['rows'])
        stock = remote.get(item_id)
        if item_id and stock is None and not problem:
            problem = 'Остаток Авито неизвестен'
        result.append({'sku': sku, 'itemId': item_id, 'quantity': group['quantity'],
                       'avitoQuantity': stock.get('quantity') if stock else None,
                       'unlimited': stock.get('is_unlimited') if stock else None,
                       'multiple': stock.get('is_multiple') if stock else None,
                       'hasActiveOrders': busy, 'error': problem,
                       'status': 'error' if problem else ('unlimited' if stock['is_unlimited'] else
                           'matches' if stock['quantity'] == group['quantity'] else 'different')})
    return sorted(result, key=lambda r: r['sku'])


def project_available(products, orders):
    """Pending delivery orders occupy stock without adding a visible status.

    Once units have moved to shipped/returned, do not subtract them again.
    Exact article/product ID only; titles never participate in this projection.
    """
    groups = aggregate_products(products)
    by_product = {str(r.get('id')): (g, r) for g in groups.values() for r in g['rows'] if r.get('id')}
    seen = set()
    for order in orders or []:
        if not isinstance(order, dict) or order.get('source') != 'avito' or order.get('status') not in ('new', 'shipped', 'returned') or order.get('stockWrittenOff'):
            continue
        if 'закрыт после возврата' in str(order.get('avitoStatus', '')).lower():
            continue
        key = str(order.get('number') or order.get('id') or '')
        if not key or key in seen:
            continue
        seen.add(key)
        linked = by_product.get(str(order.get('inventoryProductId') or order.get('productId') or ''))
        if linked and not available(linked[1]) and (order.get('inventoryProductId') or order.get('status') != 'new'):
            continue
        group = linked[0] if linked else groups.get(str(order.get('article') or '').strip())
        if group:
            group['quantity'] = max(0, group['quantity'] - _quantity(order))
    return groups


def expenses_by_sku(products, stock_rows, analytics, user_id):
    """Bind a complete period snapshot to unique SKU/item pairs, never titles."""
    groups = aggregate_products(products)
    resolved = {str(r.get('sku')): r.get('itemId') for r in stock_rows or []}
    links = {sku: g['itemId'] or resolved.get(sku) for sku, g in groups.items() if not g['error']}
    counts = defaultdict(int)
    for item_id in links.values():
        if item_id:
            counts[item_id] += 1
    result = {}
    for sku, item_id in links.items():
        if not item_id or counts[item_id] != 1:
            continue
        metrics = (analytics.get('items') or {}).get(str(item_id))
        if not isinstance(metrics, dict):
            continue
        total = metrics.get('allSpending')
        money, bonus = metrics.get('spending'), metrics.get('spendingBonus')
        if total is None and money is not None and bonus is not None:
            total = money + bonus
        if not isinstance(total, (int, float)) or not math.isfinite(total) or total < 0:
            continue
        result[sku] = {'total': total, 'money': money, 'bonus': bonus,
                       'period': analytics.get('period'), 'checkedAt': analytics.get('checkedAt'),
                       'itemId': str(item_id), 'userId': str(user_id)}
    return result
