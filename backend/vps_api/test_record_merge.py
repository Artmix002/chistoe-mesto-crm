import unittest
try:
    from .record_merge import merge_snapshot
except ImportError:
    from record_merge import merge_snapshot


class MergeTests(unittest.TestCase):
    def test_distinct_creations(self):
        base = {'data': []}
        merged, paths = merge_snapshot('clients', base, {'data': [{'id': 'a'}]},
                                       {'data': [{'id': 'b'}]})
        self.assertFalse(paths)
        self.assertEqual({x['id'] for x in merged['data']}, {'a', 'b'})

    def test_independent_fields(self):
        base = {'data': [{'id': 'a', 'name': 'A', 'phone': '1'}]}
        local = {'data': [{'id': 'a', 'name': 'B', 'phone': '1'}]}
        remote = {'data': [{'id': 'a', 'name': 'A', 'phone': '2'}]}
        merged, paths = merge_snapshot('clients', base, local, remote)
        self.assertFalse(paths)
        self.assertEqual(merged['data'][0], {'id': 'a', 'name': 'B', 'phone': '2'})

    def test_financial_conflict(self):
        def snapshot(amount):
            return {'transactions': [{'id': 't', 'amount': amount}]}
        _, paths = merge_snapshot('finance', snapshot(1), snapshot(2), snapshot(3))
        self.assertEqual(paths, [['transactions', 't', 'amount']])

    def test_delete_edit_conflict(self):
        _, paths = merge_snapshot('clients', {'data': [{'id': 'a', 'name': 'A'}]},
                                  {'data': []}, {'data': [{'id': 'a', 'name': 'B'}]})
        self.assertEqual(paths, [['data', 'a']])

    def test_same_change_and_missing_ids(self):
        base = {'data': [{'id': 'a', 'name': 'A'}]}
        changed = {'data': [{'id': 'a', 'name': 'B'}]}
        self.assertFalse(merge_snapshot('clients', base, changed, changed)[1])
        self.assertTrue(merge_snapshot('clients', base, {'data': [{}]}, changed)[1])

    def test_deal_rows(self):
        row = [''] * 22
        row[21] = 'deal-a'
        other = row.copy()
        other[21] = 'deal-b'
        merged, paths = merge_snapshot('manualDeals', {'rows': []}, {'rows': [row]}, {'rows': [other]})
        self.assertFalse(paths)
        self.assertEqual(len(merged['rows']), 2)


if __name__ == '__main__':
    unittest.main()

class ResolutionTests(unittest.TestCase):
    def test_select_local_and_custom(self):
        base = {'transactions': [{'id': 't', 'amount': 10, 'note': 'a'}]}
        local = {'transactions': [{'id': 't', 'amount': 20, 'note': 'b'}]}
        remote = {'transactions': [{'id': 't', 'amount': 30, 'note': 'a'}]}
        path = ('transactions', 't', 'amount')
        merged, _ = merge_snapshot('finance', base, local, remote, {path: {'value': 25}})
        self.assertEqual(merged['transactions'][0], {'id': 't', 'amount': 25, 'note': 'b'})
        merged, _ = merge_snapshot('finance', base, local, remote, {path: 'local'})
        self.assertEqual(merged['transactions'][0]['amount'], 20)

    def test_independent_deal_columns(self):
        row = [''] * 22
        row[21] = 'id'
        left, right = row.copy(), row.copy()
        left[1], right[19] = 'BMW', 'note'
        merged, paths = merge_snapshot('manualDeals', {'rows': [row]}, {'rows': [left]}, {'rows': [right]})
        self.assertFalse(paths)
        self.assertEqual(merged['rows'][0][1], 'BMW')
        self.assertEqual(merged['rows'][0][19], 'note')

    def test_audit_without_ids(self):
        a, b = {'action': 'A'}, {'action': 'B'}
        merged, paths = merge_snapshot('auditOnly', {'entries': []}, {'entries': [a]}, {'entries': [b]})
        self.assertFalse(paths)
        self.assertEqual(len(merged['entries']), 2)

class LegacyReviewTests(unittest.TestCase):
    def test_unknown_deletion_and_creation_require_review(self):
        try:
            from .record_merge import compare_without_base
        except ImportError:
            from record_merge import compare_without_base
        local = {'data': [{'id': 'a', 'name': 'A'}, {'id': 'a', 'name': 'A'}]}
        remote = {'data': [{'id': 'b', 'name': 'B'}]}
        merged, paths = compare_without_base('clients', local, remote)
        self.assertEqual(len(paths), 2)
        self.assertEqual(merged['data'], remote['data'])
        merged, _ = compare_without_base('clients', local, remote,
                                         {('data', 'a'): 'local', ('data', 'b'): 'local'})
        self.assertEqual(merged['data'], [{'id': 'a', 'name': 'A'}])
