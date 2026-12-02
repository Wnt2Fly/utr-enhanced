#!/usr/bin/env python3
"""Patch only a dedicated cron job. Refuse ambiguous or externally changed records."""
import sys
from pathlib import Path
CMD='/etc/persistent/utr-enhanced/service.sh'
def change(data, operation, slot=None):
    lines=data.splitlines(); entries={}
    for line in lines:
        if '=' not in line: continue
        k,v=line.split('=',1)
        if k.startswith('cron.'):
            if k in entries: raise ValueError('duplicate cron key')
            entries[k]=v
    if operation=='add':
        # First-stock candidate deliberately limits supported configurations.
        if entries.get('cron.status','disabled') not in ('enabled','disabled'): raise ValueError('unknown cron state')
        if any(k!='cron.status' for k in entries): raise ValueError('existing cron configuration: manual review required')
        old=entries.get('cron.status','absent')
        lines=[x for x in lines if not x.startswith('cron.status=')]
        lines+=['cron.status=enabled','cron.1.status=enabled','cron.1.user=ui','cron.1.job.1.status=enabled','cron.1.job.1.schedule=* * * * *',f'cron.1.job.1.cmd={CMD}']
        return '\n'.join(lines)+'\n',old
    if operation=='remove':
        expected={'cron.1.status':'enabled','cron.1.user':'ui','cron.1.job.1.status':'enabled','cron.1.job.1.schedule':'* * * * *','cron.1.job.1.cmd':CMD}
        if any(entries.get(k)!=v for k,v in expected.items()): raise ValueError('owned cron records changed; manual review required')
        if any(k.startswith('cron.1.') and k not in expected for k in entries): raise ValueError('additional jobs in owned slot; manual review required')
        lines=[x for x in lines if x.split('=',1)[0] not in expected]
        if not any(x.startswith('cron.') and not x.startswith('cron.status=') for x in lines):
            if slot not in ('enabled','disabled','absent'): raise ValueError('unknown saved cron state')
            lines=[x for x in lines if not x.startswith('cron.status=')]
            if slot!='absent': lines.append('cron.status='+slot)
        return '\n'.join(lines)+'\n',None
    raise ValueError('unknown operation')
if __name__=='__main__':
    op,src,dst,*rest=sys.argv[1:]
    out,old=change(Path(src).read_text(),op,*rest)
    Path(dst).write_text(out)
    if old is not None: print(old)
