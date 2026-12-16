"""Validate a new owner comment against live GitHub state, twice before tagging."""
import json
import os
from pathlib import Path
import re
import subprocess
import sys


def require(ok, message):
    if not ok:
        raise ValueError(message)


def validate(*, owner, actor, author, repo, sha, body, version, pr, comments, demo, runs):
    require(actor == author == owner, 'owner only')
    cmd = re.fullmatch(r'/mimo-(check|release) (v[0-9]+\.[0-9]+\.[0-9]+) ([0-9a-f]{40})', body)
    require(cmd and cmd[3] == sha and cmd[2] == 'v' + version, 'unexpected command, SHA or version')
    require(pr['merged'] and pr['base']['ref'] == 'main' and
            pr['head']['repo']['full_name'] == repo and
            pr['merge_commit_sha'] == sha, 'expected merged local PR at main tip')
    if cmd[1] == 'release':
        require(any(c['user']['id'] == owner and
                    c['updated_at'] <= pr['merged_at'] and
                    c['body'] == '/mimo-reviewed ' + pr['head']['sha']
                    for c in comments), 'missing pre-merge review confirmation')
    require(runs.get('architecture.yml') == 'success', 'main architecture CI not green')
    if demo or cmd[1] == 'release':
        require(runs.get('demo.yml') == 'success', 'main demo CI not green')
    return cmd[1], cmd[2]


def tag_and_dispatch(api, mode, tag, sha):
    require(mode == 'release', 'check only')
    api('git/refs', '-f', f'ref=refs/tags/{tag}', '-f', f'sha={sha}')
    api('actions/workflows/publish.yml/dispatches', '-f', f'ref={tag}',
        '-f', f'inputs[commit]={sha}')


def main():
    event = json.loads(Path(os.environ['GITHUB_EVENT_PATH']).read_text())
    repo = os.environ['GITHUB_REPOSITORY']
    sha = os.environ['GITHUB_SHA']
    number = event['issue']['number']
    owner = event['repository']['owner']['id']
    require(event['action'] == 'created' and 'pull_request' in event['issue'], 'new PR comments only')
    require(os.environ['GITHUB_ACTOR'] == os.environ['GITHUB_REPOSITORY_OWNER'], 'owner only')

    def api(path, *args):
        output = subprocess.check_output(['gh', 'api', f'repos/{repo}/{path}', *args])
        return json.loads(output or b'null')

    def pages(path):
        return [item for page in api(path + '?per_page=100', '--paginate', '--slurp')
                for item in page]

    pr = api(f'pulls/{number}')
    files = pages(f'pulls/{number}/files')
    require(len(files) == pr['changed_files'], 'incomplete file list')
    demo = any(f.get(k, '').startswith(('demo/', 'lib/')) or
               f.get(k) in ('pubspec.yaml', '.github/workflows/demo.yml')
               for f in files for k in ('filename', 'previous_filename'))
    runs = {}
    for name in ('architecture.yml', 'demo.yml'):
        path = f'actions/workflows/{name}/runs?branch=main&event=push&head_sha={sha}'
        result = api(path)['workflow_runs']
        if result:
            runs[name] = result[0]['conclusion']
    version, = re.findall(r'^version: (\S+)$', Path('pubspec.yaml').read_text(), re.M)
    mode, tag = validate(owner=owner, actor=event['sender']['id'],
                         author=event['comment']['user']['id'], repo=repo, sha=sha,
                         body=event['comment']['body'], version=version, pr=pr,
                         comments=pages(f'issues/{number}/comments'), demo=demo, runs=runs)
    require(api('git/ref/heads/main')['object']['sha'] == sha, 'main moved')
    print(f'Validated {mode} {tag} at {sha}', flush=True)
    if sys.argv[1:] == ['tag']:
        tag_and_dispatch(api, mode, tag, sha)


if __name__ == '__main__':
    main()
