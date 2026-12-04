# Reference for the problem report (docs/spec-report-problem.md): the filter, the report text and the GitHub issue address.
# The Mac app (Swift) and the core (C#) must give byte-for-byte the same output. Regenerate the two goldens with:
#   python3 -I shared/tests/report_reference.py shared/tests/fixtures/report-log.txt shared/tests/expected/report-filter.txt shared/tests/expected/report-sample.txt
import re, sys, urllib.parse
def filt(text, home, user, known):
    for k in known:
        if k: text = re.sub(re.escape(k), '<meeting>', text, flags=re.I)
    text = re.sub(r'(?i)\b[A-Z]:[\\/]Users[\\/][^\\/\s"\']+', '~', text)
    if home:
        for h in {home, home.replace('\\','/'), home.replace('/','\\')}:
            text = text.replace(h, '~')
    text = re.sub(r'/Users/(?!Shared\b)[^/\s"\']+', '~', text)
    text = re.sub(r'/home/[^/\s"\']+', '~', text)
    text = re.sub(r'data:[A-Za-z0-9.+/-]+;base64,[A-Za-z0-9+/=]+', 'data:…', text)
    def web(m):
        p = m.group(4)
        return m.group(0) if not p or p == '/' else m.group(1) + '://' + m.group(2) + '/…'
    text = re.sub(r'(?i)\b(https?|wss?)://([A-Za-z0-9.-]+(:\d+)?)(/[^\s"\'<>)]*)?', web, text)
    text = re.sub(r'[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}', '<email>', text)
    text = re.sub(r'(?i)\b(cookie|set-cookie|authorization|token|access_token|refresh_token|id_token|api[_-]?key|private[_-]?key|secret[_-]?key|client_secret|secret|password|passwd|sid|hsid|ssid|apisid|sapisid|nid|__Secure-[A-Za-z0-9-]*)(\s*[:=]\s*)(Bearer\s+\S+|"[^"]*"|\'[^\']*\'|[^\s;,&]+)', r'\1\2<hidden>', text)
    text = re.sub(r'(?i)\bBearer\s+[A-Za-z0-9._~+/=-]+', 'Bearer <hidden>', text)
    text = re.sub(r'(?i)\b(title|summary|subject|event)(\s*[:=]\s*)("[^"]*"|\'[^\']*\')', r'\1\2<hidden>', text)
    text = re.sub(r'(?im)^(SUMMARY|DESCRIPTION|LOCATION|ATTENDEE|ORGANIZER)\b[^\n]*$', r'\1:<hidden>', text)
    text = re.sub(r'\b[A-Za-z0-9_-]{32,}\b', '<hidden>', text)
    if user and len(user) >= 3:
        text = re.sub(r'(?i)\b' + re.escape(user) + r'\b', '<user>', text)
    return text
def parse(path):
    home=user=None; known=[]; body=[]
    for l in open(path, encoding='utf-8').read().split('\n'):
        if l.startswith('#home: '): home=l[7:]
        elif l.startswith('#user: '): user=l[7:]
        elif l.startswith('#known: '): known.append(l[8:])
        else: body.append(l)
    return home,user,known,'\n'.join(body).rstrip('\n')
def gb(n): return '%.1f GB' % (n/1e9)
def report(f, log):
    return '\n'.join(['Calendar Desk problem report',
      '(Private details are removed: email addresses, meeting titles and links, cookies, tokens, keys and your user name.)','',
      'App: Calendar Desk %s (build %s)' % (f['version'], f['build']), 'System: '+f['system'], 'Chip: '+f['chip'],
      'Runs translated: '+f['translated'], 'Free disk space: '+gb(f['free']), 'Setup stage: '+f['stage'], 'Time: '+f['time'], '',
      'Last log lines:'] + log[-60:])
def cap(s, n=120): return s if len(s) <= n else s[:n-1] + '…'
def enc(s): return urllib.parse.quote(s, safe='-._~')
BASE='https://github.com/manlybeachlabs/calendar-desk/issues/new'
def url(f):
    title = cap('Problem: ' + f['stage'] if f['stage'] else 'Problem report')
    facts = ['App: Calendar Desk %s (build %s)' % (f['version'], f['build']), 'System: '+f['system'], 'Chip: '+f['chip'],
             'Runs translated: '+f['translated'], 'Free disk space: '+gb(f['free']), 'Setup stage: '+f['stage']]
    head = '**What happened?**\n(Describe what you did and what you saw.)\n\n'
    tail = '\nThe full report is on your clipboard: paste it below.\n\n'
    body = head + '**Details**\n' + '\n'.join(cap(x) for x in facts) + '\n' + tail
    u = BASE + '?title=' + enc(title) + '&body=' + enc(body)
    if len(u) > 1900: u = BASE + '?title=' + enc(title) + '&body=' + enc(head + tail.lstrip('\n'))
    return u
if __name__ == '__main__':
    home,user,known,body = parse(sys.argv[1])
    out = filt(body, home, user, known)
    open(sys.argv[2],'w',encoding='utf-8').write(out+'\n')
    f = dict(version='0.3.1', build='301', system='macOS 15.1.1 (24B91)', chip='Apple M2 (arm64)', translated='no',
             free=12345678901, stage="Couldn't install the Calendar Desk window (firefoxpwa site install, exit status 1)", time='2026-12-04 14:30 +07:00')
    long = dict(f, stage='S'*3000, system='Ünïcode système 🚀')
    empty = dict(f, stage='', free=0)
    s = report(f, out.split('\n')) + '\n---\n' + url(f) + '\n---\n' + url(long) + '\n---\n' + url(empty) + '\n'
    open(sys.argv[3],'w',encoding='utf-8').write(s)
    print(len(url(f)), len(url(long)), len(url(empty)))
