import unittest
from virtual_settings import changed, pool


class SimulatorTests(unittest.TestCase):
    def test_cooling(self):
        original = dict(target=55, host='primary.invalid')
        for target in [35, 54, 66]:
            new = changed(original, 'PATCH', '/api/system', dict(autofanspeed=1, temptarget=target))
            self.assertEqual(new['target'], target)
        self.assertEqual(original['target'], 55)
        for target in [34, 67, True, 54.0, '54']:
            with self.assertRaises(ValueError):
                changed(original, 'PATCH', '/api/system', dict(autofanspeed=1, temptarget=target))
        for field in ['frequency', 'voltage', 'manualFanSpeed']:
            with self.assertRaises(ValueError):
                changed(original, 'PATCH', '/api/system', {'autofanspeed': 1, 'temptarget': 55, field: 0})

    def test_pool(self):
        original = dict(target=55, host='primary.invalid')
        path = '/api/system/pools/0'
        body = dict(pool('backup.invalid'), stratumPassword='*****')
        self.assertEqual(changed(original, 'PUT', path, body), dict(target=55, host='backup.invalid'))
        for key, val in [('stratumURL', 'example.org'), ('stratumPort', 80), ('stratumUser', 'other'),
                         ('stratumPassword', 'not-a-mask'), ('stratumProtocol', 'SV2')]:
            with self.assertRaises(ValueError):
                changed(original, 'PUT', path, {**body, key: val})
        for route in ['/api/system/pools/1', '/api/system/restart', path+'?extra']:
            with self.assertRaises(ValueError):
                changed(original, 'PUT', route, body)


if __name__ == '__main__':
    unittest.main()
