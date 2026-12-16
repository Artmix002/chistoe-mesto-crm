"""Run against an isolated API with a disposable crm_test_* database."""
import asyncio
import json
import os
import subprocess
import sys
import time
import urllib.request

assert os.environ.get('CRM_TEST_ISOLATED') == '1'
process = subprocess.Popen([sys.executable, '-m', 'uvicorn', 'main:app', '--host', '127.0.0.1', '--port', '18080'])


def call(operation, **fields):
    req = urllib.request.Request('http://127.0.0.1:18080/', data=json.dumps(
        {'operation': operation, **fields}).encode(), headers={'Content-Type': 'application/json'})
    with urllib.request.urlopen(req, timeout=15) as response:
        result = json.load(response)
    assert 'error' not in result, result
    return result


try:
    for _ in range(60):
        try:
            urllib.request.urlopen('http://127.0.0.1:18080/', timeout=1).close()
            break
        except OSError:
            time.sleep(1)
    token = call('login', userId='owner', pin='1111')['sessionToken']

    def push(cid, revision, rows):
        return call('pushChanges', sessionToken=token, schemaVersion=3, changes=[{
            'id': cid, 'payload': {'schemaVersion': 3, 'kind': 'snapshot', 'scope': 'manualDeals',
                                  'mergeProtocol': 1, 'baseRevision': revision, 'rows': rows}}])

    def row(identifier, amount):
        value = [''] * 22
        value[5], value[21] = amount, identifier
        return value

    async def verify():
        import websockets
        async with websockets.connect('ws://127.0.0.1:18080/sync-events') as socket:
            await socket.send(json.dumps({'sessionToken': token}))
            assert json.loads(await socket.recv())['type'] == 'ready'
            a, b = row('a', '100'), row('b', '200')
            assert push('one', 0, [a])['acceptedIds'] == ['one']
            async def changed():
                while True:
                    if json.loads(await socket.recv())['type'] == 'changed':
                        return
            await asyncio.wait_for(changed(), 8)
            # Revision zero has no prior snapshot. Establish a shared base first.
            base = call('readWorkspace', sessionToken=token)['revisions']['manualDeals']
            left = list(a)
            left[19] = 'left'
            assert push('two', base, [left])['acceptedIds'] == ['two']
            assert push('three', base, [a, b])['acceptedIds'] == ['three']
            base = call('readWorkspace', sessionToken=token)['revisions']['manualDeals']
            rows = call('readWorkspace', sessionToken=token)['workspace']['manualDeals']
            first = next(r for r in rows if r[21] == 'a')
            first[5] = '150'
            assert push('four', base, rows)['acceptedIds'] == ['four']
            other = [list(r) for r in rows]
            next(r for r in other if r[21] == 'a')[5] = '250'
            assert push('five', base, other)['conflicts']
            assert push('four', base, rows)['acceptedIds'] == ['four']
            history = call('recordHistory', sessionToken=token, scope='manualDeals', field='rows', id='a')['history']
            assert len(history) >= 3
            final = call('readWorkspace', sessionToken=token)['workspace']['manualDeals']
            assert {r[21] for r in final} == {'a', 'b'}
            assert next(r for r in final if r[21] == 'a')[5] == '150'
    asyncio.run(verify())
    print('Runtime sync, WebSocket, merge, conflict, idempotency and history passed')
finally:
    process.terminate()
    process.wait(timeout=10)
