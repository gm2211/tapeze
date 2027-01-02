// Plain flat config with no npm imports, so `eslint scripts` runs without
// installing anything next to the repo.
const readonly = names => Object.fromEntries(names.map(n => [n, 'readonly']));

export default [
  {
    files: ['scripts/**/*.js', 'lint/fixtures/js/**/*.js'],
    languageOptions: {
      ecmaVersion: 2022,
      sourceType: 'commonjs',
      globals: readonly([
        // Node
        'Buffer', '__dirname', '__filename', 'clearInterval', 'clearTimeout', 'console',
        'exports', 'module', 'process', 'require', 'setInterval', 'setTimeout', 'URL',
        // Callbacks that Playwright runs inside the page
        'document', 'window',
      ]),
    },
    rules: {
      'constructor-super': 'error',
      'eqeqeq': ['error', 'always', { null: 'ignore' }],
      'no-cond-assign': 'error',
      'no-const-assign': 'error',
      'no-constant-condition': 'error',
      'no-dupe-args': 'error',
      'no-dupe-else-if': 'error',
      'no-dupe-keys': 'error',
      'no-duplicate-case': 'error',
      'no-empty': ['error', { allowEmptyCatch: true }],
      'no-fallthrough': 'error',
      'no-func-assign': 'error',
      'no-redeclare': 'error',
      // Requirement "Developer tools stay offline" (openspec/specs/developer-tools).
      // lint/fixtures/js holds a file that must fail and one that must pass.
      'no-restricted-syntax': ['error',
        {
          selector: "CallExpression[callee.name='require'][arguments.0.value=/^(node:)?(http|https|net|http2|dgram)$|^(axios|node-fetch|undici)$/]",
          message: 'Requirement "Developer tools stay offline": tools render local captures only.',
        },
        {
          selector: "CallExpression[callee.name='fetch']",
          message: 'Requirement "Developer tools stay offline": tools render local captures only.',
        },
      ],
      'no-self-assign': 'error',
      'no-self-compare': 'error',
      'no-sparse-arrays': 'error',
      'no-undef': 'error',
      'no-unreachable': 'error',
      'no-unsafe-finally': 'error',
      'no-unsafe-negation': 'error',
      'no-unused-vars': 'error',
      'no-use-before-define': ['error', { functions: false }],
      'use-isnan': 'error',
      'valid-typeof': 'error',
    },
  },
];
