import copy
import unittest

from unittest.mock import Mock

from guard import validate, tag_and_dispatch


class GuardTest(unittest.TestCase):
    def setUp(self):
        sha = 'a' * 40
        self.args = dict(
            owner=1, actor=1, author=1, repo='a/b', sha=sha,
            body=f'/mimo-release v1.2.0 {sha}', version='1.2.0',
            pr=dict(merged=True, merge_commit_sha=sha,
                    base=dict(ref='main'), merged_at='2026-04-10',
                    head=dict(repo=dict(full_name='a/b'), sha='b' * 40)),
            comments=[dict(user=dict(id=1), body='/mimo-reviewed ' + 'b' * 40,
                           updated_at='2026-04-09')],
            demo=True, runs={'architecture.yml': 'success', 'demo.yml': 'success'})

    def test_reject(self):
        for change in (dict(owner=2), dict(actor=2), dict(author=2),
                       dict(body=self.args['body'] + '\n'), dict(sha='c' * 40),
                       dict(version='1.2.1'), dict(comments=[]), dict(runs={}),
                       dict(runs={'architecture.yml': 'success', 'demo.yml': 'failure'})):
            with self.subTest(change=change), self.assertRaises(ValueError):
                validate(**(self.args | change))

    def test_wrong_pr(self):
        for key, value in [('merged', False), ('base', dict(ref='dev')),
                           ('merge_commit_sha', 'f' * 40)]:
            with self.assertRaises(ValueError):
                validate(**(self.args | dict(pr=self.args['pr'] | {key: value})))
        for key, value in [('sha', 'd' * 40), ('repo', dict(full_name='fork/b'))]:
            args = copy.deepcopy(self.args)
            args['pr']['head'][key] = value
            with self.assertRaises(ValueError):
                validate(**args)

    def test_isolation(self):
        self.assertEqual(validate(**self.args), ('release', 'v1.2.0'))
        self.args.update(body='/mimo-check v1.2.0 ' + 'a' * 40, comments=[],
                         demo=False, runs={'architecture.yml': 'success'})
        self.assertEqual(validate(**self.args), ('check', 'v1.2.0'))
        api = Mock()
        with self.assertRaises(ValueError):
            tag_and_dispatch(api, *validate(**self.args), self.args['sha'])
        api.assert_not_called()
        api.side_effect = RuntimeError('tag exists')
        with self.assertRaises(RuntimeError):
            tag_and_dispatch(api, 'release', 'v1.2.0', self.args['sha'])
        self.assertEqual(api.call_count, 1)


if __name__ == '__main__':
    unittest.main()
