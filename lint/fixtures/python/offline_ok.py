"""Must pass: local files and subprocess only (Developer tools stay offline)."""
import json
import subprocess

print(json.dumps(subprocess.run(["true"], check=False).returncode))
