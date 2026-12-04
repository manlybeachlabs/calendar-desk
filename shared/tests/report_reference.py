# Reference for the problem report form (docs/spec-report-form.md): the scrubber, the proof of work, the report payload,
# the file rows, the Copy text and the GitHub addresses. The Mac app (Swift) and the core (C#) must give byte-for-byte
# the same output. Stdlib only. Run from anywhere:
#   python3 -I shared/tests/report_reference.py --test     check everything (needs jsonschema for the payload schema check)
#   python3 -I shared/tests/report_reference.py --write    regenerate the goldens in shared/tests/expected/
#
# Scenario fixture (shared/tests/fixtures/report-form-<name>.json), field names:
#   facts      {version, build, os, os_version, arch, translated (true|false|null), free_gb (number|null),
#               system (text for about.txt), chip (text for about.txt)}
#   about      {setup_stage (the "Setup stage:" line), web_tool, engine}
#   trigger, stage, step (left out of the payload for feedback), issues [{code,title,detail?,confirmed}]
#   literals   {titles [..], name, computer, account}
#   app_log    [lines]  or  app_log_generate {template, count}   (line i = template with "{n}" -> i, 1-based)
#   setup_log  [lines]  or  setup_log_generate {template, count}  (both optional: a missing file is left out)
#   note, email, ticked [file names]  (ticked absent: all files ticked)
import hashlib, json, os, re, sys, urllib.parse

HERE = os.path.dirname(os.path.abspath(__file__))
CONTRACT = os.path.join(HERE, 'report-contract')
FIXTURES = os.path.join(HERE, 'fixtures')
EXPECTED = os.path.join(HERE, 'expected')

CATEGORIES = ['emails', 'names', 'paths', 'links', 'tokens', 'titles']
SCRUBBER_VERSION = '2'
TEST_CHALLENGE = 'v1.16.1764838800000.' + '0' * 32 + '.' + '0' * 64
TEST_NONCE = '121421'
MAX_FILE_BYTES = 262144
MAX_BODY_BYTES = 1000000
MAX_FILES = 12
APP_LOG_LINES = 200

# ----------------------------------------------------------------------------------------------------- 1. the scrubber

# step 0: the characters the service refuses in long text
_BAD = re.compile('[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f­؜​-‏ -‮⁠-⁩﻿]')


def clean(text):
    return _BAD.sub('', text.replace('\r\n', '\n').replace('\r', '\n'))


# Regex flavour chosen: Python's default Unicode mode (like ICU and .NET: \b and \s are Unicode-aware), not re.ASCII. JavaScript's
# \b is ASCII-only, but every vendored case passes either way. Flags: i -> re.I, m -> re.M. "$1" in a replacement -> group 1.
_rules_cache = {}


def load_rules():
    if 'r' not in _rules_cache:
        with open(os.path.join(CONTRACT, 'rules.json'), encoding='utf-8') as f:
            data = json.load(f)
        rules = []
        for r in data['rules']:
            fl = (re.I if 'i' in r['flags'] else 0) | (re.M if 'm' in r['flags'] else 0)
            rules.append((r['category'], re.compile(r['pattern'], fl), r['replacement']))
        _rules_cache['r'] = (data, rules)
    return _rules_cache['r']


def _sub_count(rx, repl, text, counts, cat):
    n = [0]

    def f(m):
        n[0] += 1
        return repl.replace('$1', m.group(1)) if '$1' in repl else repl

    out = rx.sub(f, text)
    counts[cat] += n[0]
    return out


# the text inside the placeholders (`[host].local` has `local` outside the brackets): a literal found inside one is skipped
PLACEHOLDER_WORDS = ['email', 'name', 'user', 'host', 'title', 'token', 'ip', 'mac', 'removed', 'temp', 'disk', 'meeting link',
                     'private key', 'local']


def _literal(text, lit, repl, cat, counts, whole_word=False):
    if len(lit) < 3 or any(lit.lower() in w for w in PLACEHOLDER_WORDS):
        return text
    p = re.escape(lit)
    if whole_word:  # not inside a longer run of letters, digits or _ (\w is Unicode here)
        p = r'(?<!\w)' + p + r'(?!\w)'
    return _sub_count(re.compile(p, re.I), repl, text, counts, cat)


def scrub(text, literals=None):
    """literals: {titles: [..], name, computer, account}. Returns (text, removed) with removed = the six counts."""
    literals = literals or {}
    counts = {c: 0 for c in CATEGORIES}
    text = clean(text)
    _, rules = load_rules()
    for cat, rx, repl in rules:
        text = _sub_count(rx, repl, text, counts, cat)
    for t in literals.get('titles') or []:
        text = _literal(text, t, '[title]', 'titles', counts)
    if literals.get('name'):
        text = _literal(text, literals['name'], '[name]', 'names', counts)
    comp = literals.get('computer')
    if comp:
        forms = []
        for f in (comp, comp.replace(' ', '-'), comp.replace("'", '').replace('’', '').replace(' ', '-')):
            if f not in forms:
                forms.append(f)
        for f in sorted(forms, key=len, reverse=True):  # stable: longest first
            text = _literal(text, f, '[host]', 'names', counts)
    if literals.get('account'):
        text = _literal(text, literals['account'], '[user]', 'names', counts, whole_word=True)
    return text, counts


# ----------------------------------------------------------------------------------------------------- 2. proof of work

def pow_ok(challenge, nonce, difficulty):
    h = hashlib.sha256((challenge + str(nonce)).encode('utf-8')).digest()
    return difficulty <= 0 or int.from_bytes(h, 'big') >> (256 - difficulty) == 0


def solve(challenge, difficulty):
    n = 0
    while not pow_ok(challenge, n, difficulty):
        n += 1
    return n


# ----------------------------------------------------------------------------------------------------- 3. the report

def split_lines(text):
    """Lines with their "\\n" kept (a last line without one stays as it is). Only "\\n" separates lines."""
    parts = text.split('\n')
    out = [p + '\n' for p in parts[:-1]]
    if parts[-1]:
        out.append(parts[-1])
    return out


def ublen(s):
    return len(s.encode('utf-8'))


def cut_bytes(s, limit):
    b = s.encode('utf-8')
    if len(b) <= limit:
        return s
    return b[:limit].decode('utf-8', 'ignore')  # a character split at the end is dropped


def limit_file(text):
    """At most 262144 bytes: oldest lines first; one line over the limit is cut at a character boundary. -> (text, lines left out)"""
    if ublen(text) <= MAX_FILE_BYTES:
        return text, 0
    lines = split_lines(text)
    size = ublen(text)
    i = 0
    while size > MAX_FILE_BYTES and len(lines) - i > 1:
        size -= ublen(lines[i])
        i += 1
    return cut_bytes(''.join(lines[i:]), MAX_FILE_BYTES), i


def size_text(n):
    if n < 1024:
        return '%d bytes' % n
    kb = (n + 512) // 1024
    if kb < 1024:
        return '%d KB' % kb
    return '%.1f MB' % (((n * 10 + 524288) // 1048576) / 10)


def removed_line(removed, left_out=0):
    sing = {'emails': 'email', 'names': 'name', 'paths': 'path', 'links': 'link', 'tokens': 'token', 'titles': 'title'}
    parts = ['%d %s' % (removed[c], sing[c] if removed[c] == 1 else c) for c in CATEGORIES if removed[c]]
    s = 'removed: ' + ', '.join(parts) if parts else 'nothing to remove'
    if left_out:
        s += '; %d oldest lines left out to fit' % left_out
    return s


def fit_text(s, pattern, limit, replace=' '):
    s = re.sub(pattern, replace, s)
    s = re.sub(' +', ' ', s).strip(' ')[:limit].strip(' ')
    return s or 'unknown'


def _log_text(fx, key):
    if key in fx:
        lines = fx[key]
    elif key + '_generate' in fx:
        g = fx[key + '_generate']
        lines = [g['template'].replace('{n}', str(i)) for i in range(1, g['count'] + 1)]
    else:
        return None
    return ''.join(l + '\n' for l in lines)


def about_text(fx):
    f, a = fx['facts'], fx['about']
    t = f.get('translated')
    if t is None:
        tr = 'unknown'
    elif not t:
        tr = 'no'
    else:
        tr = {'macos': 'yes (Rosetta)', 'windows': 'yes (x64 emulation on Arm)'}.get(f['os'], 'yes')
    free = 'unknown' if f.get('free_gb') is None else '%.1f GB' % f['free_gb']
    return ('App: Calendar Desk %s (build %s)\nSystem: %s\nChip: %s (%s)\nRuns translated: %s\nFree disk space: %s\n'
            'Setup stage: %s\nWeb app tool: %s\nBrowser engine: %s\n') % (
        f['version'], f['build'], f['system'], f['chip'], f['arch'], tr, free, a['setup_stage'], a['web_tool'], a['engine'])


COUNT_PATTERNS = [
    ('emails', r'\[email\]'),
    ('names', r'\[(?:host|user|name|ip|mac)\]'),
    ('names', r'(?:^|(?<=[\s"\'=(:/]))~(?=[/\\\s"\']|$)'),
    ('paths', r'\[(?:temp|disk)\]'),
    ('links', r'\[meeting link\]'),
    ('links', r'\?\[removed\]'),
    ('tokens', r'\[token\]'),
    ('tokens', r'\[private key\]'),
    ('titles', r'\[title\]'),
]


def count_placeholders(text):
    """The counts shown and sent for a file: the placeholders in its final text (spec: Counts in a report)."""
    out = dict.fromkeys(CATEGORIES, 0)
    for cat, pat in COUNT_PATTERNS:
        out[cat] += len(re.findall(pat, text, re.M))
    return out


def build_files(fx):
    """The file list as the form shows it: [{name, kind, text, removed, left_out, ticked}] (scrubbed, per-file limits applied)."""
    lit = fx.get('literals') or {}
    raw = [('about.txt', 'diagnostic', about_text(fx))]
    s = _log_text(fx, 'setup_log')
    if s is not None:
        raw.append(('setup.log', 'setup', s))
    a = _log_text(fx, 'app_log')
    if a is not None:
        raw.append(('app.log', 'app-log', ''.join(split_lines(a)[-APP_LOG_LINES:])))
    ticked = fx.get('ticked')
    files = []
    for name, kind, text in raw:
        t, _ = scrub(text, lit)
        t, left = limit_file(t)
        removed = count_placeholders(t)
        files.append({'name': name, 'kind': kind, 'text': t, 'removed': removed, 'left_out': left,
                      'ticked': (name in ticked) if ticked is not None else True})
    return files


def _esc_len(s):  # bytes of s inside a JSON string (ensure_ascii False), without the quotes
    return ublen(json.dumps(s, ensure_ascii=False)) - 2


def body_bytes(payload):
    return ublen(json.dumps(payload, ensure_ascii=False, separators=(',', ':')))


RESERVE = 30000  # room kept for the note and email when the form fits the body


def fit_body(files, make_payload, reserve=RESERVE):
    """Whole body at most 1 000 000 bytes: while too big, the ticked log file (kind setup or app-log) with the most text
    (ties: the earlier in the list) loses its oldest line. Changes files in place."""
    size = body_bytes(make_payload(files)) + reserve
    lines = {}
    while size > MAX_BODY_BYTES:
        cands = [f for f in files if f['ticked'] and f['kind'] in ('setup', 'app-log') and f['text']]
        if not cands:
            break
        f = max(cands, key=lambda c: (ublen(c['text']), -files.index(c)))
        ls = lines.setdefault(f['name'], split_lines(f['text']))
        if len(ls) <= 1:  # one line left: cut it
            f['text'] = cut_bytes(f['text'], max(0, ublen(f['text']) - (size - MAX_BODY_BYTES)))
            ls[:] = [f['text']] if f['text'] else []
            size = body_bytes(make_payload(files)) + reserve
            continue
        gone = ls.pop(0)
        f['left_out'] += 1
        f['text'] = ''.join(ls)
        size -= _esc_len(gone)


def build_payload(fx, files):
    f = fx['facts']
    note = clean(fx.get('note') or '').strip(' \t\n')[:4000]
    email = (fx.get('email') or '').strip(' \t\n')[:254]

    def make(fl, typed=True):
        p = {'app': 'calendar-desk', 'version': f['version'],
             'build': fit_text(f['build'], r'[^A-Za-z0-9 ._+-]', 40),
             'os': f['os'], 'os_version': fit_text(f['os_version'], r'[\x00-\x1f\x7f]', 80),
             # arch has no space in its pattern (spec bug): characters outside the set are dropped, not made spaces
             'arch': fit_text(f['arch'], r'[^A-Za-z0-9_.-]', 16, ''),
             'translated': f.get('translated'), 'free_gb': f.get('free_gb'), 'trigger': fx['trigger']}
        if fx['trigger'] != 'feedback':
            p['stage'] = fx['stage']
            p['step'] = fx['step']
        issues = []
        for i in fx.get('issues') or []:
            d = {'code': i['code'], 'title': i['title']}
            if i.get('detail'):
                d['detail'] = scrub(i['detail'], fx.get('literals'))[0][:2000]
            d['confirmed'] = i['confirmed']
            issues.append(d)
        p['issues'] = issues
        p['user'] = {'message': note if typed else ''}
        if email and typed:
            p['user']['email'] = email
        p['files'] = [{'name': x['name'], 'kind': x['kind'], 'text': x['text'], 'removed': dict(x['removed'])}
                      for x in fl if x['ticked']]
        p['scrubber_version'] = SCRUBBER_VERSION
        p['pow'] = {'challenge': TEST_CHALLENGE, 'nonce': TEST_NONCE}
        return p

    # the form fits the body when it opens: the note and email still empty, RESERVE bytes kept free for them; the body
    # that is sent has them in and is not fitted again (RESERVE covers them)
    fit_body(files, lambda fl: make(fl, False))
    for x in files:  # the counts are those of the final text, also after the body was trimmed
        x['removed'] = count_placeholders(x['text'])
    return make(files)


def rows_text(files):
    return ''.join('[%s] %s | %s | %s\n' % ('x' if f['ticked'] else ' ', f['name'], size_text(ublen(f['text'])),
                                            removed_line(f['removed'], f['left_out'])) for f in files)


ANSWER = {True: 'Yes', False: 'No', None: 'Not sure'}


def copy_text(fx, files):
    feedback = fx['trigger'] == 'feedback'
    about = next(f for f in files if f['name'] == 'about.txt')['text']
    out = 'Calendar Desk %s\n' % ('feedback' if feedback else 'problem report') + about
    if not feedback:
        out += '\nWhat we noticed:\n'
        iss = fx.get('issues') or []
        out += ''.join('- %s — %s\n' % (i['title'], ANSWER[i['confirmed']]) for i in iss) if iss else '- Nothing unusual found.\n'
    note = clean(fx.get('note') or '').strip(' \t\n')
    out += '\nWhat happened:\n' + (note if note else '(no note)') + '\n'
    for f in files:
        if f['ticked']:
            out += '\n=== %s (%s) ===\n' % (f['name'], removed_line(f['removed'], f['left_out']))
            if f['text']:
                out += f['text'] if f['text'].endswith('\n') else f['text'] + '\n'
    return out


def cap(s, n=120):
    return s if len(s) <= n else s[:n - 1] + '…'


def enc(s):
    return urllib.parse.quote(s, safe='-._~')


ISSUES_URL = 'https://github.com/manlybeachlabs/calendar-desk/issues/new'


def problem_url_from(facts, stage):
    """Step 1 rules: title "Problem: <stage>", six short facts, the log never in the address."""
    title = cap('Problem: ' + stage if stage else 'Problem report')
    head = '**What happened?**\n(Describe what you did and what you saw.)\n\n'
    tail = '\nThe full report is on your clipboard: paste it below.\n\n'
    body = head + '**Details**\n' + '\n'.join(cap(x) for x in facts) + '\n' + tail
    u = ISSUES_URL + '?title=' + enc(title) + '&body=' + enc(body)
    if len(u) > 1900:
        u = ISSUES_URL + '?title=' + enc(title) + '&body=' + enc(head + tail.lstrip('\n'))
    return u


def problem_url(files):
    """The facts are the first six lines of about.txt (the last of them is "Setup stage: <stage>")."""
    about = next(f for f in files if f['name'] == 'about.txt')['text'].split('\n')
    return problem_url_from(about[:6], about[5][len('Setup stage: '):])


def feedback_url(files):
    about = next(f for f in files if f['name'] == 'about.txt')['text'].split('\n')
    body = '**Your feedback**\n\n\n**Details**\n' + about[0] + '\n' + about[1] + '\n'
    return ISSUES_URL + '?labels=feedback&title=' + enc('Feedback: ') + '&body=' + enc(body)


SCENARIOS = ['error', 'menu', 'after-crash', 'feedback', 'limits']


BIG = ('limits',)   # scenarios whose goldens would be megabytes: the goldens hold sizes and SHA-256 of the file texts instead


def sha(text):
    return hashlib.sha256(text.encode('utf-8')).hexdigest()


def summarize_payload(p):
    """The payload with each file's text replaced by {sha256, bytes} (UTF-8 of the text)."""
    q = dict(p)
    q['files'] = [dict(f, text={'sha256': sha(f['text']), 'bytes': ublen(f['text'])}) for f in p['files']]
    return q


def summarize_text(t):
    """rows, then the Copy text, then the addresses: the Copy text replaced by its size and SHA-256."""
    i = t.index('---\n')
    j = t.rindex('---\nproblem ')
    body = t[i + 4:j]
    return t[:i + 4] + 'copy text: %d bytes, sha256 %s\n' % (ublen(body), sha(body)) + t[j:]


def scenario(name):
    """-> (payload dict, golden .json text, golden .txt text)"""
    with open(os.path.join(FIXTURES, 'report-form-%s.json' % name), encoding='utf-8') as f:
        fx = json.load(f)
    files = build_files(fx)
    payload = build_payload(fx, files)
    j = json.dumps(summarize_payload(payload) if name in BIG else payload, indent=1, ensure_ascii=False) + '\n'
    t = (rows_text(files) + '---\n' + copy_text(fx, files) + '---\nproblem ' + problem_url(files) + '\nfeedback ' +
         feedback_url(files) + '\n')
    if name in BIG:
        t = summarize_text(t)
    return payload, j, t


# ----------------------------------------------------------------------------------------- literal and old-filter goldens

def parse_header_file(path):
    """Header lines "#title: x" (several), "#name: ", "#computer: ", "#account: " (also the old "#known: " = a title and
    "#user: " = the account; "#home: " is ignored); the rest is the body without trailing newlines."""
    lit = {'titles': []}
    body = []
    with open(path, encoding='utf-8') as f:
        for l in f.read().split('\n'):
            m = re.match(r'#(title|known|name|computer|account|user|home): (.*)$', l)
            if not m:
                body.append(l)
            elif m.group(1) in ('title', 'known'):
                lit['titles'].append(m.group(2))
            elif m.group(1) in ('account', 'user'):
                lit['account'] = m.group(2)
            elif m.group(1) != 'home':
                lit[m.group(1)] = m.group(2)
    return lit, '\n'.join(body).rstrip('\n')


def literals_golden():
    lit, body = parse_header_file(os.path.join(FIXTURES, 'report-scrub-literals.txt'))
    out, removed = scrub(body, lit)
    return out + '\n---\n' + json.dumps(removed, separators=(',', ':')) + '\n'


def filter_golden():
    lit, body = parse_header_file(os.path.join(FIXTURES, 'report-log.txt'))
    return scrub(body, lit)[0]


def legacy_report(f, log):  # the step 1 report text, kept only for report-sample.txt
    gb = lambda n: '%.1f GB' % (n / 1e9)
    return '\n'.join(['Calendar Desk problem report',
                      '(Private details are removed: email addresses, meeting titles and links, cookies, tokens, keys and your user name.)', '',
                      'App: Calendar Desk %s (build %s)' % (f['version'], f['build']), 'System: ' + f['system'], 'Chip: ' + f['chip'],
                      'Runs translated: ' + f['translated'], 'Free disk space: ' + gb(f['free']), 'Setup stage: ' + f['stage'],
                      'Time: ' + f['time'], '', 'Last log lines:'] + log[-60:])


def sample_golden():
    gb = lambda n: '%.1f GB' % (n / 1e9)

    def url(f):
        return problem_url_from(['App: Calendar Desk %s (build %s)' % (f['version'], f['build']), 'System: ' + f['system'],
                                 'Chip: ' + f['chip'], 'Runs translated: ' + f['translated'],
                                 'Free disk space: ' + gb(f['free']), 'Setup stage: ' + f['stage']], f['stage'])

    out = filter_golden()
    f = dict(version='0.3.1', build='301', system='macOS 15.1.1 (24B91)', chip='Apple M2 (arm64)', translated='no',
             free=12345678901, stage="Couldn't install the Calendar Desk window (firefoxpwa site install, exit status 1)",
             time='2026-12-04 14:30 +07:00')
    long = dict(f, stage='S' * 3000, system='Ünïcode système \U0001F680')
    empty = dict(f, stage='', free=0)
    return legacy_report(f, out.split('\n')) + '\n---\n' + url(f) + '\n---\n' + url(long) + '\n---\n' + url(empty) + '\n'


def goldens():
    """-> {path: text} of every golden"""
    g = {}
    for n in SCENARIOS:
        _, j, t = scenario(n)
        g[os.path.join(EXPECTED, 'report-form-%s.json' % n)] = j
        g[os.path.join(EXPECTED, 'report-form-%s.txt' % n)] = t
    g[os.path.join(EXPECTED, 'report-scrub-literals.txt')] = literals_golden()
    g[os.path.join(EXPECTED, 'report-filter.txt')] = filter_golden() + '\n'
    g[os.path.join(EXPECTED, 'report-sample.txt')] = sample_golden()
    return g


def write_all():
    for p, t in goldens().items():
        with open(p, 'w', encoding='utf-8', newline='') as f:
            f.write(t)
        print('wrote', os.path.relpath(p, os.path.dirname(HERE)))


# ------------------------------------------------------------------------------------------------------------- tests

def run_tests():
    fails = []

    def check(ok, msg):
        if not ok:
            fails.append(msg)
            print('FAIL', msg)

    # rules table sanity
    data, rules = load_rules()
    check(data['version'] == SCRUBBER_VERSION, 'rules version')
    check(sorted(data['categories']) == sorted(['titles', 'tokens', 'links', 'emails', 'names', 'paths']), 'rules categories')
    ids = [r['id'] for r in data['rules']]
    check(len(ids) == len(set(ids)), 'rule ids are unique')
    for r in data['rules']:
        check(r['category'] in data['categories'], 'category of ' + r['id'])
        check(set(r['flags']) <= set('im'), 'flags of ' + r['id'])
        check('(?<' not in r['pattern'] and not re.search(r'\\[1-9]', r['pattern']), 'no lookbehind or backreference in ' + r['id'])
        check(set(re.findall(r'\$\d', r['replacement'])) <= {'$1'}, 'replacement of ' + r['id'])
        if '$1' in r['replacement']:
            check(re.compile(r['pattern']).groups >= 1, 'group for $1 in ' + r['id'])
        sample = r['replacement'].replace('$1', 'x')  # a rule must not match its own replacement
        check(not re.compile(r['pattern'], (re.I if 'i' in r['flags'] else 0) | re.M).fullmatch(sample), 'idempotent ' + r['id'])
    check(len(rules) == len(data['rules']), 'rules loaded')

    # scrub cases
    cdir = os.path.join(CONTRACT, 'scrub-cases')
    for d in sorted(os.listdir(cdir)):
        rd = lambda n: open(os.path.join(cdir, d, n), encoding='utf-8', newline='').read()
        out, removed = scrub(rd('input.txt'))
        check(out == rd('expected.txt'), 'case %s text' % d)
        check(removed == json.loads(rd('removed.json')), 'case %s counts %s' % (d, removed))
        check(count_placeholders(out) == removed, 'case %s placeholder counts %s' % (d, count_placeholders(out)))
        again, r2 = scrub(out)
        check(again == out and not any(r2.values()), 'case %s rescrub removes nothing' % d)

    # scrub details
    check(clean('a\r\nb\rc\x00​d­e﻿') == 'a\nb\ncde', 'clean')
    check(scrub('hi Jane Example', {'name': 'Jane Example'})[0] == 'hi [name]', 'name literal')
    check(scrub('ab Ab', {'account': 'ab'})[0] == 'ab Ab', 'literal under 3 characters skipped')
    check(scrub('mail jane@example.com', {'account': 'jane'}) == ('mail [email]', dict(zip(CATEGORIES, (1, 0, 0, 0, 0, 0)))), 'email with account')
    check(scrub('the user', {'account': 'user'})[0] == 'the user', 'placeholder word skipped')
    check(scrub('a meeting link and a private key, host', {'account': 'ink', 'name': 'private key', 'computer': 'local'})[0] == 'a meeting link and a private key, host', 'literal inside a placeholder skipped')
    check(scrub('jane janet jane_x Jane.', {'account': 'jane'})[0] == '[user] janet jane_x [user].', 'account whole word')

    # proof of work
    check(solve(TEST_CHALLENGE, 16) == int(TEST_NONCE), 'pow vector')
    c8 = 'v1.8.1764838800000.' + '1' * 32 + '.' + '2' * 64
    n8 = solve(c8, 8)
    check(pow_ok(c8, n8, 8) and hashlib.sha256((c8 + str(n8)).encode()).digest()[0] == 0, 'pow difficulty 8')

    # helpers
    check([size_text(n) for n in (812, 1024, 12 * 1024, 262144, 1048576, 1258291)] ==
          ['812 bytes', '1 KB', '12 KB', '256 KB', '1.0 MB', '1.2 MB'], 'size text')
    z = {c: 0 for c in CATEGORIES}
    check(removed_line(z) == 'nothing to remove', 'removed none')
    check(removed_line(dict(z, emails=2, names=1, paths=3), 5) ==
          'removed: 2 emails, 1 name, 3 paths; 5 oldest lines left out to fit', 'removed line')
    check(fit_text('301 (debug)', r'[^A-Za-z0-9 ._+-]', 40) == '301 debug', 'fit build')
    check(fit_text('', r'x', 5) == 'unknown', 'fit empty')
    t, left = limit_file('a\n' * 200000)
    check(ublen(t) <= MAX_FILE_BYTES and left == 200000 - MAX_FILE_BYTES // 2, 'limit_file oldest lines first')
    t, left = limit_file('é' * 200000)
    check(ublen(t) == MAX_FILE_BYTES and left == 0, 'limit_file one long line')

    # goldens
    for p, t in goldens().items():
        have = open(p, encoding='utf-8', newline='').read() if os.path.exists(p) else None
        check(have == t, 'golden ' + os.path.basename(p))

    # payload checks and schema
    validator = None
    try:
        import jsonschema
        with open(os.path.join(CONTRACT, 'report-v1.1.schema.json'), encoding='utf-8') as f:
            schema = json.load(f)
        jsonschema.Draft202012Validator.check_schema(schema)
        validator = jsonschema.Draft202012Validator(schema)
    except ImportError:
        check(False, 'jsonschema is not installed (pip install jsonschema in a venv)')
    for n in SCENARIOS:
        # the big scenario's golden holds a summary: its real payload is rebuilt from the fixture
        p = scenario(n)[0] if n in BIG else json.loads(open(os.path.join(EXPECTED, 'report-form-%s.json' % n), encoding='utf-8').read())
        if validator:
            for e in validator.iter_errors(p):
                check(False, '%s schema: %s %s' % (n, list(e.absolute_path), e.message[:100]))
        check(body_bytes(p) <= MAX_BODY_BYTES, n + ' body size %d' % body_bytes(p))
        check(len(p['files']) <= MAX_FILES, n + ' file count')
        check(all(ublen(f['text']) <= MAX_FILE_BYTES for f in p['files']), n + ' file size')
        check('website' not in p, n + ' no website')
        check(p['pow'] == {'challenge': TEST_CHALLENGE, 'nonce': TEST_NONCE}, n + ' pow')
        check(list(p)[:3] == ['app', 'version', 'build'] and list(p)[-3:] == ['files', 'scrubber_version', 'pow'], n + ' key order')
        if p['trigger'] == 'feedback':
            check('stage' not in p and 'step' not in p and p['issues'] == [], n + ' feedback has no stage, step, issues')
        else:
            check('stage' in p and 'step' in p, n + ' has stage and step')
        for f in p['files']:  # what is sent is already scrubbed, and its counts are the placeholders in it
            check(count_placeholders(f['text']) == f['removed'], '%s %s counts are the placeholders' % (n, f['name']))
            check(not any(scrub(f['text'])[1].values()), '%s %s rescrub removes nothing' % (n, f['name']))
    with open(os.path.join(EXPECTED, 'report-form-limits.txt'), encoding='utf-8') as f:
        check('oldest lines left out to fit' in f.read(), 'limits scenario trims lines')

    print('FAILED %d' % len(fails) if fails else 'all report reference tests passed')
    return 1 if fails else 0


if __name__ == '__main__':
    if sys.argv[1:] == ['--test']:
        sys.exit(run_tests())
    elif sys.argv[1:] == ['--write']:
        write_all()
    elif len(sys.argv) == 4 and sys.argv[1] == '--summarize':   # payload|text <file>: the golden form of a big scenario's output
        data = open(sys.argv[3], encoding='utf-8', newline='').read()
        sys.stdout.write(json.dumps(summarize_payload(json.loads(data)), indent=1, ensure_ascii=False) + '\n' if sys.argv[2] == 'payload'
                         else summarize_text(data))
    else:
        print('usage: report_reference.py --test | --write | --summarize payload|text <file>')
        sys.exit(2)
