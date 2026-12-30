import unittest
from boundary import check_paths


class BoundaryTests(unittest.TestCase):
    def setUp(self):
        self.apple = 'App/Store/FleetNotificationDelivery.swift'
        self.port = 'Ports/Windows/Sources/Example.swift'
        self.blob = b'100644 blob content'
        self.base = {self.apple: self.blob, 'project.yml': self.blob, 'Package.swift': self.blob}

    def test_port_addition(self):
        check_paths(self.base, {**self.base, self.port: self.blob, 'Android/Checks.java': self.blob})

    def test_port_rename_from_protected(self):
        head = self.base.copy()
        head[self.port] = head.pop(self.apple)
        with self.assertRaises(ValueError):
            check_paths(self.base, head)

    def test_protected_changes(self):
        for name, value in [(self.apple, b'100644 blob edited'), (self.apple, b'100755 blob content'),
                            ('project.yml', b'100644 blob added-target-dependency'),
                            ('Package.swift', b'100644 blob added-package'),
                            ('Sources/HashFleetCore/Added.swift', self.blob),
                            (self.port, b'120000 blob symlink')]:
            with self.subTest(name=name, value=value), self.assertRaises(ValueError):
                check_paths(self.base, {**self.base, name: value})


if __name__ == '__main__':
    unittest.main()
