"""Run a positive and negative proof through the trusted production checker."""
from pathlib import Path
import hashlib, json, subprocess, sys, tempfile
problem = Path(sys.argv[1]).resolve()
config = json.loads((problem / '.open-math/open.json').read_text())
policy = problem / config['policy']['path']
commit = subprocess.check_output(['git', 'rev-parse', 'HEAD'], text=True).strip()
revision = subprocess.check_output(['git', '-C', problem, 'rev-parse', 'HEAD'], text=True).strip()
assert commit == config['protocol']['commit']
assert hashlib.sha256(policy.read_bytes()).hexdigest() == config['policy']['sha256']
cases = {
    'keccak-proving': ('packCount', '(blocks : Nat) : 512 * (blocks + 1) = 512 * blocks + 512', 'by simp [Nat.mul_add]'),
    'verified-ethereum': ('chunkOrder', '(xs ys zs : List Nat) : (xs ++ ys) ++ zs = xs ++ (ys ++ zs)', 'List.append_assoc xs ys zs'),
    'pq-evm-blueprints': ('claimBytesCount', '(b : Nat) : 96 * (b + 1) = 96 * b + 96', 'by simp [Nat.mul_add]'),
}
name, statement, proof = cases[config['id']]
with tempfile.TemporaryDirectory() as work:
    artifact = Path(work) / 'fixture.json'
    for body, expected in [(proof, True), ('by sorry', False)]:
        artifact.write_text(json.dumps({'version':2, 'imports':[], 'dependencies':[], 'theorem':'Readiness.'+name,
            'source':'namespace Readiness\ntheorem '+name+' '+statement+' := '+body+'\nend Readiness\n'}, ensure_ascii=False, indent=2) + '\n')
        result = subprocess.run([sys.executable,'scripts/verify_open.py',str(artifact),'--policy',str(policy),
            '--policy-hash',config['policy']['sha256'],'--head',revision,'--base',revision,'--protocol-commit',commit,
            '--repository',config['repository']], capture_output=True,text=True)
        report = json.loads(result.stdout)
        assert report['production_verified'] is expected and result.returncode == (0 if expected else 1), report
        if not expected: assert any(word in report['error'].lower() for word in ('sorry','axiom','warning')), report
        print(name, 'passed six-kernel verification' if expected else 'incomplete proof rejected')
