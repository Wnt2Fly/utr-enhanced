import hashlib
from pathlib import Path
for p in [Path('service.sh'), *sorted(Path('v05').glob('*'))]:
    print(f'{hashlib.sha256(p.read_bytes()).hexdigest()}  {p.as_posix()}')
