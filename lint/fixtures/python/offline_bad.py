"""Must fail TID251: a network import (Developer tools stay offline)."""
import urllib.request

print(urllib.request.urlopen)
