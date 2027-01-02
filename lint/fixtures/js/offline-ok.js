// Must pass: local files only (Developer tools stay offline).
const fs = require('fs');
const path = require('path');
console.log(fs.existsSync(path.join(__dirname, 'offline-ok.js')));
