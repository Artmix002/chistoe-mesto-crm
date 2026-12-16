"""Exercise the actual backup scripts using disposable Docker resources only."""
import io
import os
from pathlib import Path
import shutil
import subprocess
import tarfile
import tempfile
import unittest
import uuid

from PIL import Image

SCRIPTS = Path(__file__).resolve().parent


@unittest.skipUnless(os.getenv('CRM_TEST_BACKUP_DOCKER') == '1', 'Docker integration is opt-in')
class BackupIntegrationTest(unittest.TestCase):
    def test_backup_restore_and_photo_decoding(self):
        project = 'crm-backup-test-' + uuid.uuid4().hex
        env = {**os.environ, 'COMPOSE_PROJECT_NAME': project, 'BACKUP_DIR': './backups'}
        for key in ('COMPOSE_FILE', 'COMPOSE_PROFILES'):
            env.pop(key, None)
        with tempfile.TemporaryDirectory(prefix='crm-backup-test-') as directory:
            root = Path(directory)
            for name in ('backup.sh', 'verify_backup.sh', 'verify_media_archive.py'):
                shutil.copy2(SCRIPTS / name, root / name)
            (root / 'docker-compose.yml').write_text("""
services:
  db:
    image: postgres:16-alpine
    environment:
      POSTGRES_USER: crm
      POSTGRES_PASSWORD: test-only
      POSTGRES_DB: crm
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U crm -d crm"]
      interval: 2s
      timeout: 3s
      retries: 30
  api:
    image: postgres:16-alpine
    entrypoint: ["sh", "-c"]
    command: ["sleep 600"]
    volumes:
      - media:/data/media
      - content:/data/content-media
volumes:
  media:
  content:
""", encoding='utf-8')

            def run(args, data=None, check=True):
                result = subprocess.run(args, cwd=root, env=env, input=data,
                                        capture_output=True, timeout=300)
                if check and result.returncode:
                    self.fail(f'{args} failed: {result.stderr.decode(errors="replace")}')
                return result

            compose = ['docker', 'compose']
            try:
                run([*compose, 'up', '-d', '--wait'])
                tables = ('crm_users', 'crm_sessions', 'crm_changes', 'crm_snapshots',
                          'crm_revisions', 'crm_configuration')
                sql = ''.join(f'CREATE TABLE {table}(id integer primary key);\n' for table in tables)
                sql += 'INSERT INTO crm_users VALUES (1);\n'
                run([*compose, 'exec', '-T', 'db', 'psql', '-v', 'ON_ERROR_STOP=1',
                     '-U', 'crm', '-d', 'crm'], sql.encode())
                image = io.BytesIO()
                Image.new('RGB', (8, 8), 'orange').save(image, format='PNG')
                photo = image.getvalue()
                for folder in ('media', 'content-media'):
                    run([*compose, 'exec', '-T', 'api', 'sh', '-c',
                         f'cat > /data/{folder}/photo.png'], photo)
                run(['bash', 'backup.sh'])
                dump = next((root / 'backups').glob('crm-*.sql.gz'))
                run(['bash', 'verify_backup.sh', str(dump)])
                stamp = dump.name.removeprefix('crm-').removesuffix('.sql.gz')
                for folder in ('media', 'content-media'):
                    archive = root / 'backups' / f'{folder}-{stamp}.tar.gz'
                    # Read restored bytes directly; never extract archive paths.
                    with tarfile.open(archive, 'r:gz') as tar:
                        member = next(m for m in tar if m.name.endswith('photo.png'))
                        self.assertEqual(tar.extractfile(member).read(), photo)
                with dump.open('ab') as output:
                    output.write(b'corrupted')
                self.assertNotEqual(run(['bash', 'verify_backup.sh', str(dump)],
                                        check=False).returncode, 0)
            finally:
                run([*compose, 'down', '-v', '--remove-orphans'], check=False)


if __name__ == '__main__':
    unittest.main()
