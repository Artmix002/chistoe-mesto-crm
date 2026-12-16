"""Check the real FastAPI application registers its routes without a database."""
import unittest


class ApiImportTest(unittest.TestCase):
    def test_real_app_routes(self):
        from backend.vps_api.main import app

        paths = {getattr(route, 'path', '') for route in app.routes}
        self.assertIn('/content-media/{name}', paths)
        self.assertTrue(any('POST' in (getattr(route, 'methods', None) or set())
                            for route in app.routes))


if __name__ == '__main__':
    unittest.main()
