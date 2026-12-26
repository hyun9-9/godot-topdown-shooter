"""로컬 프로필을 분리하여 Godot 근거리 통신 검사를 실행한다. Python 3.10 이상."""
from pathlib import Path
from tempfile import TemporaryDirectory
from contextlib import ExitStack
import argparse
import os
import subprocess
import time

GAME = Path(__file__).resolve().parents[1] / 'game'
CASES = ('pair', 'resume', 'checkpoint', 'city', 'survival', 'journey', 'full', 'convoy', 'rules', 'duel', 'baegun', 'baegun4', 'baegun_coop', 'baegun_family')


def run(name, godot, temp):
    tests = 'lan_' + {'full': 'pair', 'duel': 'rules'}.get(name, name) + '_test'
    city = name in ('baegun', 'baegun4', 'baegun_coop', 'baegun_family')
    if city:
        tests = {'baegun': 'baegun_lan_test', 'baegun4': 'baegun_party_test', 'baegun_coop': 'baegun_coop_test', 'baegun_family': 'baegun_family_lan_test'}[name]
    count = 4 if name in ('full', 'convoy', 'baegun4') else 2
    command = [godot, '--headless', '--path', str(GAME), '--script',
               f'res://tests/{tests}.gd', '--', '--loopback']
    if city:
        command.extend(['--test-dir=' + str(temp / name), '--port=' + str(23000 + os.getpid() % 20000)])
    if name in ('full', 'duel'):
        command.append(name)
    with ExitStack() as files:
        jobs = []
        try:
            for i in range(count):
                home = temp / name / str(i)
                home.mkdir(parents=True)
                env = dict(os.environ)
                for key in ('HOME', 'APPDATA', 'LOCALAPPDATA', 'XDG_DATA_HOME', 'XDG_CONFIG_HOME', 'XDG_CACHE_HOME'):
                    env[key] = str(home)
                path = home / 'test.log'
                output = files.enter_context(path.open('wb'))
                proc = subprocess.Popen(command + ['host' if i == 0 else 'guest'],
                                        env=env, stdout=output, stderr=subprocess.STDOUT)
                jobs.append((proc, path))
                if i == 0:
                    start = time.monotonic()
                    while 'WAIT_GUEST' not in path.read_text(errors='replace', encoding='utf-8'):
                        if proc.poll() is not None or time.monotonic() - start > 40:
                            raise RuntimeError('방장 실행 실패')
                        time.sleep(.15)
            deadline = time.monotonic() + 125
            for proc, _ in jobs:
                proc.wait(timeout=max(1, deadline - time.monotonic()))
        except (RuntimeError, subprocess.TimeoutExpired) as err:
            print(name, err)
        finally:
            for proc, _ in jobs:
                if proc.poll() is None:
                    proc.kill()
                    proc.wait()
        ok = len(jobs) == count
        for proc, path in jobs:
            log = path.read_text(errors='replace', encoding='utf-8')
            if proc.returncode or 'PASS' not in log or any(t in log for t in ('ERROR:', 'FAIL', 'leaked at exit')):
                print(path, log)
                ok = False
        print(name, count, 'PASS' if ok else 'FAIL', flush=True)
        return ok


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--godot', default='godot')
    parser.add_argument('cases', nargs='*', help=' '.join(CASES))
    args = parser.parse_args()
    if any(case not in CASES for case in args.cases):
        parser.error('검사 이름은 ' + ', '.join(CASES) + ' 중에서 선택한다.')
    with TemporaryDirectory(prefix='godot-lan-') as sandbox:
        results = [run(case, args.godot, Path(sandbox)) for case in dict.fromkeys(args.cases or CASES)]
        raise SystemExit(int(not all(results)))
