"""Verify that archived photos can be decoded without extracting untrusted paths."""
import io
import sys
import tarfile
import warnings

from PIL import Image

MAX_IMAGE_BYTES = 64 * 1024 * 1024
IMAGE_SUFFIXES = ('.jpg', '.jpeg', '.png', '.webp')


def verify_media_archive(path):
    count = 0
    with warnings.catch_warnings(), tarfile.open(path, 'r:gz') as archive:
        warnings.simplefilter('error', Image.DecompressionBombWarning)
        for member in archive:
            if not member.isfile() or not member.name.lower().endswith(IMAGE_SUFFIXES):
                continue
            if member.size > MAX_IMAGE_BYTES:
                raise ValueError(f'Image exceeds verification limit: {member.name}')
            with archive.extractfile(member) as source:
                data = source.read(MAX_IMAGE_BYTES + 1)
            if len(data) != member.size:
                raise ValueError(f'Truncated image: {member.name}')
            try:
                with Image.open(io.BytesIO(data)) as image:
                    image.verify()
                with Image.open(io.BytesIO(data)) as image:
                    image.load()
            except Exception as error:
                raise ValueError(f'Cannot decode image: {member.name}') from error
            count += 1
    return count


if __name__ == '__main__':
    print(f'Images decoded: {verify_media_archive(sys.argv[1])}')
