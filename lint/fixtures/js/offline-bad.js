// Must fail no-restricted-syntax: network access (Developer tools stay offline).
const https = require('node:https');
https.get('https://example.com');
fetch('https://example.com');
