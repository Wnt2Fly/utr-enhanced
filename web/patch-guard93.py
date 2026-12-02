from pathlib import Path
import sys,re
p=Path(sys.argv[1]); s=p.read_text(); block=Path(__file__).with_name('guard93.sh').read_text()
s=re.sub(r'(?ms)^# UTR_RC3_GUARD_BEGIN\n.*?^# UTR_RC3_GUARD_END\n','',s)
assert s.startswith('#!/bin/sh\n')
p.write_text(s.replace('#!/bin/sh\n','#!/bin/sh\nPATH=/usr/sbin:/usr/bin:/sbin:/bin\n'+block,1) if not s.startswith('#!/bin/sh\nPATH=/usr/sbin:/usr/bin:/sbin:/bin\n') else s.replace('#!/bin/sh\nPATH=/usr/sbin:/usr/bin:/sbin:/bin\n','#!/bin/sh\nPATH=/usr/sbin:/usr/bin:/sbin:/bin\n'+block,1))
