"""Single server executor; persistent cache, retry state, and account binding.

Stock writes require an operator-verified reservation contract. Read failures
never turn into quantities, and analytics never mutate product cards/sales.
"""
from __future__ import annotations
import fcntl
import json
import os
import threading
import time
from pathlib import Path
from datetime import datetime, timezone, timedelta
try:
    from .avito_inventory import AvitoClient, AvitoError, aggregate_products, stock_report, expenses_by_sku
except ImportError:
    from avito_inventory import AvitoClient, AvitoError, aggregate_products, stock_report, expenses_by_sku


class AvitoService:
    def __init__(self, directory, snapshot, client_factory=AvitoClient, clock=time.time):
        self.directory = Path(directory)
        self.snapshot = snapshot
        self.client_factory = client_factory
        self.clock = clock
        self.wakeup = threading.Event()
        self.stopped = threading.Event()
        self.thread = None

    def _read(self, name):
        try:
            value = json.loads((self.directory / name).read_text())
            return value if isinstance(value, dict) else {}
        except FileNotFoundError:
            return {}

    def _save(self, name, value):
        self.directory.mkdir(parents=True, exist_ok=True, mode=0o700)
        path = self.directory / name
        temp = self.directory / (name + '.tmp')
        fd = os.open(temp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, 'w') as stream:
            json.dump(value, stream, ensure_ascii=False, allow_nan=False)
        os.replace(temp, path)

    def configure(self, client_id, client_secret, user_id):
        if not all(isinstance(v, str) and v.strip() for v in [client_id, client_secret, user_id]) or not user_id.isdigit():
            raise AvitoError('Не заполнены ключи и ID выбранного профиля Авито')
        client = self.client_factory(client_id.strip(), client_secret.strip())
        profile = client.authorize(user_id)  # verify ownership BEFORE persisting
        with self._lock(block=True):
            old = self._read('credentials.json')
            self._save('credentials.json', {'clientId': client_id.strip(), 'clientSecret': client_secret.strip(), 'userId': str(profile['id'])})
            if old.get('userId') != str(profile['id']):
                self._save('state.json', {'userId': str(profile['id']), 'stage': 'pending'})
        self.wakeup.set()
        return self.status()

    def _lock(self, block=False):
        from contextlib import contextmanager
        @contextmanager
        def locked():
            self.directory.mkdir(parents=True, exist_ok=True, mode=0o700)
            with open(self.directory / 'executor.lock', 'a') as file:
                fcntl.flock(file, fcntl.LOCK_EX | (0 if block else fcntl.LOCK_NB))
                try:
                    yield
                finally:
                    fcntl.flock(file, fcntl.LOCK_UN)
        return locked()

    def status(self):
        state = self._read('state.json')
        configured = bool(self._read('credentials.json').get('clientId'))
        products, _, _ = self.snapshot()
        expenses = expenses_by_sku(products, state.get('stockRows'), state.get('analytics') or {}, state.get('userId'))
        return {'expensesBySku': expenses, 'ok': True, 'configured': configured, 'stockWritesEnabled': self._writes_verified(state.get('userId')),
                'writeNotice': 'Запись остатков включается после проверки брони для выбранного профиля', **state}

    def _writes_verified(self, user_id):
        # Explicitly binds calibration to an account; changing accounts revokes it.
        return bool(user_id) and os.getenv('AVITO_STOCK_VERIFIED_USER_ID') == str(user_id)

    def start(self):
        if self.thread and self.thread.is_alive():
            return
        def run():
            while not self.stopped.is_set():
                try:
                    self.tick()
                except Exception:
                    # No credentials or response bodies in logs. tick saves safe errors.
                    pass
                self.wakeup.wait(15)
                self.wakeup.clear()
        self.thread = threading.Thread(target=run, name='avito-sync', daemon=True)
        self.thread.start()

    def stop(self):
        self.stopped.set()
        self.wakeup.set()
        if self.thread:
            self.thread.join(timeout=2)

    def tick(self):
        try:
            with self._lock():
                return self._tick_locked()
        except BlockingIOError:
            return  # another worker owns the queue, including after a restart

    def _tick_locked(self):
        config = self._read('credentials.json')
        if not config.get('clientId'):
            return
        state = self._read('state.json')
        now = self.clock()
        if state.get('retryAt', 0) > now:
            return
        products, orders, revision = self.snapshot()
        stocks_due = now >= state.get('stockNextAt', 0) or revision != state.get('revision')
        stats_due = now >= state.get('analyticsNextAt', 0)
        if not stocks_due and not stats_due:
            return
        state.update(stage='running', userId=config['userId'], startedAt=now)
        self._save('state.json', state)
        try:
            client = self.client_factory(config['clientId'], config['clientSecret'])
            client.authorize(config['userId'])
        except AvitoError as exc:
            state.update(stage='error', error=str(exc), retryAt=now + max(60, exc.retry_after))
            self._save('state.json', state)
            return
        if stocks_due and now >= state.get('stockRetryAt', 0):
            try:
                groups = aggregate_products(products)
                unresolved = [sku for sku, g in groups.items() if not g['itemId'] and not g['error']]
                if unresolved:
                    resolved = client.resolve_ids(unresolved)
                    products = [dict(r, avitoItemId=str(resolved[r['sku'].strip()]))
                                if isinstance(r, dict) and str(r.get('sku') or '').strip() in resolved and not r.get('avitoItemId') else r
                                for r in products]
                    groups = aggregate_products(products)
                ids = sorted({g['itemId'] for g in groups.values() if g['itemId'] and not g['error']})
                remote, errors = client.stocks(ids)
                report = stock_report(products, orders, remote, errors)
                state.update(stockRows=report, stockCheckedAt=now, stockError=None,
                             revision=revision, stockNextAt=now + 120)
                # No positive writes until the profile's reservation semantics
                # have actually been tested. Never write against an old snapshot.
                if self._writes_verified(config['userId']):
                    candidates = [r for r in report if r['status'] == 'different' and not r['hasActiveOrders'] and r['multiple'] and not r['unlimited']]
                    latest_products, latest_orders, latest_revision = self.snapshot()
                    if latest_revision == revision and latest_orders == orders:
                        updates = [{'item_id': r['itemId'], 'external_id': r['sku'], 'quantity': int(r['quantity'])} for r in candidates]
                        results = client.update_stocks(updates) if updates else {}
                        # Read-after-write verification; HTTP 200 alone is insufficient.
                        confirmed, failed = client.stocks([r['item_id'] for r in updates]) if updates else ({}, {})
                        for row in report:
                            outcome = results.get(row['itemId'])
                            if outcome:
                                row['writeSuccess'] = outcome['success']
                                row['error'] = '; '.join(str(v) for v in outcome['errors']) or failed.get(row['itemId'])
                                stock = confirmed.get(row['itemId'])
                                if stock:
                                    row['avitoQuantity'] = stock['quantity']
                                row['status'] = 'confirmed' if outcome['success'] and not row['error'] and row['avitoQuantity'] == row['quantity'] else 'error'
                                if row['status'] == 'error' and not row['error']:
                                    row['error'] = 'Остаток после записи не подтверждён'
            except AvitoError as exc:
                state.update(stockError=str(exc), stockRetryAt=now + max(120, exc.retry_after))
        if stats_due:
            try:
                today = datetime.fromtimestamp(now, timezone(timedelta(hours=3))).date()
                period = {'from': str(today - timedelta(days=269)), 'to': str(today)}
                pending = state.get('analyticsPending') or {}
                if pending.get('period') != period:
                    pending = {'period': period, 'offset': 0, 'items': {}}
                items, total = client.analytics_page(config['userId'], period['from'], period['to'], pending['offset'])
                pending['items'].update(items)
                pending['offset'] += 1000
                state['analyticsNextAt'] = now + 61
                if pending['offset'] >= total:
                    # Replace the complete period snapshot; never append amounts.
                    state.update(analytics={'period': period, 'items': pending['items'], 'checkedAt': now},
                                 analyticsPending=None, analyticsError=None, analyticsNextAt=now + 900)
                else:
                    state['analyticsPending'] = pending
            except AvitoError as exc:
                state.update(analyticsError=str(exc), analyticsNextAt=now + max(61, exc.retry_after))
        state.update(stage='error' if state.get('stockError') or state.get('analyticsError') else 'ready',
                     finishedAt=self.clock(), error=None, retryAt=0)
        self._save('state.json', state)
        return state
