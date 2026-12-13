# Run on MINIX by gen-kitty-go.sh as: kitty +launch kitty-gen-go.py <srcdir>
#
# kitty generates part of its Go code (the kitten's) by running kitty
# (gen/go_code.py imports kitty's modules, fast_data_types among them), so a
# cross build cannot do it on the build host: this runs it with the MINIX
# kitty in a built kitty tree, without the SIMD assembly generator (pure Go,
# "go run" on the host), and prints the generated files as a base64 gzipped
# tarball between markers on stdout.

import base64
import io
import os
import subprocess
import sys
import tarfile
import time

src = sys.argv[-1]
os.chdir(src)
start = time.time() - 2

sys.path.insert(0, src)  # the gen package (kitty's modules are loaded already)
import gen.go_code as go_code  # noqa: E402

go_code.start_simdgen = lambda: subprocess.Popen(['true'])
go_code.main([sys.executable, 'go-code'])

generated = []
for dirpath, dirnames, filenames in os.walk('.'):
    dirnames[:] = [d for d in dirnames if d not in ('.git', 'build', '__pycache__')]
    for f in filenames:
        p = os.path.join(dirpath, f)[2:]
        if os.path.getmtime(p) >= start and (
                '_generated' in f or p.startswith('tools/')):
            generated.append(p)

buf = io.BytesIO()
with tarfile.open(fileobj=buf, mode='w:gz') as tf:
    for p in sorted(generated):
        tf.add(p)
data = base64.encodebytes(buf.getvalue()).decode()
print('KITTY-GEN-GO-BEGIN', len(generated))
sys.stdout.write(data)
print('KITTY-GEN-GO-END')
