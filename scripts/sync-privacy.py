"""Synchronize the in-app and static privacy policy from docs/PRIVACY_POLICY.md."""
import argparse
import re
from datetime import date
from html import escape
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PAGE = ROOT / 'site/privacy/index.html'
POLICY = ROOT / 'entry/src/main/ets/core/ShuYoPrivacyPolicy.ets'
EMAIL = 'shuyoharmony@outlook.com'
SITE = 'https://rskzayton.github.io/ShuYoHarmony/'


def read(path):
    return path.read_text(encoding='utf-8-sig').strip()


def write(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(data.rstrip() + '\n', encoding='utf-8', newline='\n')


def document(path):
    """Small, explicit Markdown subset. A blank line separates each text block."""
    header, *sections = read(path).split('\n## ')
    title, *intro = header.strip().split('\n\n')
    if not title.startswith('# ') or not sections or not intro:
        raise ValueError(f'Check headings and blank lines in {path}')
    parsed = []
    for section in sections:
        heading, *paragraphs = section.strip().split('\n\n')
        if not paragraphs or '\n' in heading:
            raise ValueError(f'Invalid section in {path}: {heading}')
        parsed.append((heading, paragraphs))
    return title[2:], intro, parsed


def sync_app(policy, sync):
    title, intro, sections = policy
    version, effective, notice, summary = intro
    version = date.fromisoformat(version.removeprefix('政策版本 ')).isoformat()
    effective = date.fromisoformat(effective.removeprefix('生效日期 ')).isoformat()
    if EMAIL not in str(sections) or 'com.rinzemorino.shuyo' not in str(sections):
        raise ValueError('Verify contact address and package name in the policy')
    module = read(ROOT / 'entry/src/main/module.json5')
    for permission in re.findall(r'"name"\s*:\s*"(ohos\.permission\.\w+)"', module):
        if permission not in str(sections):
            raise ValueError('Missing permission disclosure: ' + permission)

    def literal(value):
        return "'" + value.replace('\\', '\\\\').replace("'", "\\'").replace('\n', '\\n') + "'"

    fields = {
        'policyVersion': version, 'effectiveDate': effective,
        'appDisplayName': title.removesuffix('隐私政策'),
        'onlinePolicyUrl': SITE + 'privacy/',
        'issuesUrl': 'https://github.com/rskzayton/ShuYoHarmony/issues',
        'personalPortNotice': notice, 'summaryText': summary,
    }
    lines = ['  // Generated from docs/PRIVACY_POLICY.md by scripts/sync-privacy.py.']
    lines.extend(f'  static readonly {name}: string = {literal(value)};' for name, value in fields.items())
    lines.extend(['', '  static readonly sections: ShuYoPrivacySection[] = ['])
    entries = []
    for heading, paragraphs in sections:
        body = " +\n        ".join(literal(p + ('\n\n' if i < len(paragraphs) - 1 else ''))
                                  for i, p in enumerate(paragraphs))
        entries.append('    {\n      title: ' + literal(heading) + ',\n      body:\n        ' + body + '\n    }')
    lines.extend([',\n'.join(entries), '  ];', '  // End generated policy.'])
    source = read(POLICY)
    start = source.index('  // Generated from docs/PRIVACY_POLICY.md')
    end = source.index('  // End generated policy.', start) + len('  // End generated policy.')
    expected = source[:start] + '\n'.join(lines) + source[end:]
    if expected != source:
        if not sync:
            raise ValueError('Policy changed. Run python scripts/sync-privacy.py and review the diff.')
        write(POLICY, expected)


def paragraph(text):
    if text in ('在线隐私政策 ' + SITE + 'privacy/', '隐私权利与数据删除 ' + SITE + 'privacy-rights/'):
        return ''  # Both links already appear in the page navigation.
    linked = escape(text).replace(EMAIL, f'<a href="mailto:{EMAIL}">{EMAIL}</a>')
    if text.startswith('提交真实评价前'):
        linked = '<strong>' + linked + '</strong>'
    return '<p>' + linked + '</p>'


def sync_page(policy, sync):
    title, intro, sections = policy
    title = escape(title.replace('（鸿蒙个人移植版）', ' '))
    meta = escape(' · '.join(intro[:2]))
    lead = '\n'.join(paragraph(p) for p in intro[2:])
    links, content = [], []
    for i, (heading, paragraphs) in enumerate(sections, 1):
        label = heading.split('、', 1)[-1].replace('访问、更正、删除与撤回', '更正、删除与撤回')
        links.append(f'<a href="#part-{i}">{escape(label)}</a>')
        body = '\n'.join(filter(None, map(paragraph, paragraphs)))
        content.append(f'<section id="part-{i}"><h2>{escape(heading)}</h2>\n{body}</section>')
    before, after = '<main id="main">', '</main>'
    source = read(PAGE)
    if source.count(before) != 1 or source.count(after) != 1:
        raise ValueError('Expected a single main element in the privacy page')
    body = f"""
    <div class="page-head"><div class="wrap">
      <p class="crumb"><a href="../index.html">SHU友</a> / 隐私政策</p>
      <h1>{title}</h1>
      <p class="meta">{meta}</p>
    </div></div>
    <div class="wrap reader">
      <aside><details open><summary>本页目录</summary>
        <nav aria-label="本页目录">{''.join(links)}</nav>
      </details></aside>
      <article>
        <div class="lead">{lead}</div>
        {''.join(content)}
        <div class="actions">
          <a class="button" href="../privacy-rights/index.html">查看删除与撤回步骤 <span>→</span></a>
          <a class="text-link" href="#top">回到顶部 ↑</a>
        </div>
      </article>
    </div>
"""
    expected = source.split(before)[0] + before + body + after + source.split(after)[1]
    if expected != source:
        if not sync:
            raise ValueError('Privacy page differs. Run python scripts/sync-privacy.py and review the diff.')
        write(PAGE, expected)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--check', action='store_true', help='Do not write changes. Fail if out of sync.')
    args = parser.parse_args()
    data = document(ROOT / 'docs/PRIVACY_POLICY.md')
    sync_app(data, not args.check)
    sync_page(data, not args.check)
    print('OK: docs, app and website privacy policy in sync.')
