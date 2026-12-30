"""Run the existing project screenshot runner. Keep per-line tracing off the game drive.
Run from the 游戏源码 folder. Example: python -B _tasks/harbor/capture.py review -- --city-no-raid
"""
import sys,subprocess,tempfile,shutil,re
from pathlib import Path


def run():
    tag=sys.argv[1]
    if not re.fullmatch('[A-Za-z0-9_-]{1,60}',tag):raise SystemExit('Use an alphanumeric shot name')
    folder=Path('_shots')
    folder.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(prefix='bay-render-') as tmp:
        base=str(Path(tmp)/tag)
        cmd=[sys.executable,'-B','_tasks/trailer/run_hidden.py','.',base]+sys.argv[2:]
        print('tracing in',tmp,flush=True)
        p=subprocess.run(cmd,stdout=subprocess.PIPE,text=True,errors='replace')
        print(p.stdout.strip())
        out=''
        err=''
        for name in ('out','err'):
            path=Path(base+'_'+name+'.txt')
            if not path.is_file():continue
            data=path.read_text('utf8',errors='replace')
            if name=='err':err=data
            else:out=data
            shutil.copy2(path,folder/path.name)
        for row in out.splitlines():
            if re.match(r'^\[(survey|bay-play|harbor|street|city-test|city-loop|city-raid|co-test|city-coast-test|city-ext-test|mc-test|city-.*-test|dk-test)\]',row):
                print(row[:1550])
        print('quit leak lines',err.count('leaked'), 'runtime errors',len(re.findall(r'^((SCRIPT |SHADER )?ERROR:)(?! Buffer with GL ID| .* RID)',err,re.M)))
        lines=err.splitlines()
        errors=0
        for i,row in enumerate(lines):
            if 'ERROR:' in row and not ('leak' in row or 'RID' in row):
                print('\n'.join(lines[i:i+4])[:620])
                errors+=1
                if errors>=9:break
        if p.returncode!=0 or 'exit 0 ' not in p.stdout or errors:sys.exit(1)


if __name__=='__main__':run()
