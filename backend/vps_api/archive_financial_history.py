"""Install a verified, immutable legacy import. Existing archives are never overwritten."""
import argparse
import hashlib
import json
import os
from pathlib import Path

import psycopg


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--id', required=True)
    parser.add_argument('--payload', required=True, type=Path)
    parser.add_argument('--workbook', required=True, type=Path)
    args = parser.parse_args()
    payload = json.loads(args.payload.read_text(encoding='utf-8'))
    if set(payload) != {'deals', 'accounting', 'expenses'}:
        raise ValueError('Expected deals, accounting and expenses')
    if not all(isinstance(rows, list) and all(isinstance(row, list) and
               all(isinstance(cell, str) for cell in row) for row in rows)
               for rows in payload.values()):
        raise ValueError('Invalid rows')
    if not all(payload.values()) or not all(len(row) >= 17 for row in payload['deals']):
        raise ValueError('Incomplete import')
    workbook = args.workbook.read_bytes()
    if not workbook.startswith(b'PK'):
        raise ValueError('Expected an XLSX workbook')
    digest = hashlib.sha256(workbook).hexdigest()
    dsn = os.environ['DATABASE_URL'].replace('postgresql+psycopg://', 'postgresql://')
    with psycopg.connect(dsn) as conn:
        conn.execute('''create table if not exists crm_financial_archives (
          id text primary key, payload jsonb not null, workbook bytea not null,
          sha256 text not null, created_at timestamptz not null default now())''')
        old = conn.execute('select payload,sha256 from crm_financial_archives where id=%s for update',
                           (args.id,)).fetchone()
        if old:
            if old != (payload, digest):
                raise ValueError('Archive already exists with different content')
        else:
            conn.execute('insert into crm_financial_archives(id,payload,workbook,sha256) values (%s,%s::jsonb,%s,%s)',
                         (args.id, json.dumps(payload, ensure_ascii=False), workbook, digest))
        saved = conn.execute('select payload,workbook,sha256 from crm_financial_archives where id=%s',
                             (args.id,)).fetchone()
        if saved[0] != payload or hashlib.sha256(bytes(saved[1])).hexdigest() != saved[2]:
            raise ValueError('Archive verification failed')
    print('Verified archive:', args.id, {key: len(rows) for key, rows in payload.items()})


if __name__ == '__main__':
    main()
