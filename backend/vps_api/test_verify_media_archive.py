import io
from pathlib import Path
import tarfile
import tempfile
import unittest

from PIL import Image
from backend.vps_api.verify_media_archive import verify_media_archive


class MediaArchiveTest(unittest.TestCase):
    def test_decodes_images_and_rejects_truncated_photos(self):
        image = io.BytesIO()
        Image.new('RGB', (12, 12), 'red').save(image, format='PNG')
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / 'media.tar.gz'

            def archive(data):
                with tarfile.open(path, 'w:gz') as output:
                    entry = tarfile.TarInfo('../../photo.png')
                    entry.size = len(data)
                    output.addfile(entry, io.BytesIO(data))

            archive(image.getvalue())
            self.assertEqual(verify_media_archive(path), 1)
            archive(image.getvalue()[:24])
            with self.assertRaisesRegex(ValueError, 'Cannot decode image'):
                verify_media_archive(path)


if __name__ == '__main__':
    unittest.main()
