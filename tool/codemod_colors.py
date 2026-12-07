import re, sys, pathlib
root = pathlib.Path(sys.argv[1])
M = {
 'grey': {None:'gray500','50':'gray50','100':'gray100','200':'gray200','300':'gray300','400':'gray400','500':'gray500','600':'gray600','700':'gray700','800':'gray800','850':'gray800','900':'gray900'},
 'blueGrey': {None:'gray600','50':'gray50','300':'gray400','400':'gray500','600':'gray600','700':'gray700'},
 'teal': {None:'bgBrand','50':'bgBrandSubtle','700':'teal700'},
 'cyan': {None:'bgBrand','50':'bgBrandSubtle','100':'teal100','200':'teal200','600':'teal600','700':'teal700','800':'bgBrand','900':'teal900'},
 'green': {None:'iconSuccess','50':'bgSuccessSubtle','100':'green100','200':'green100','300':'green100','600':'iconSuccess','700':'textSuccess','800':'textSuccess'},
 'red': {None:'iconDanger','50':'bgDangerSubtle','100':'red100','200':'red100','300':'red100','400':'borderDanger','600':'bgDanger','700':'textDanger','800':'textDanger'},
 'orange': {None:'iconWarning','50':'bgWarningSubtle','100':'amber100','200':'amber100','300':'amber100','600':'iconWarning','700':'iconWarning','800':'textWarning'},
 'amber': {None:'iconWarning','50':'bgWarningSubtle','200':'amber100','400':'iconWarning','700':'iconWarning','900':'textWarning'},
 'blue': {None:'iconInfo','50':'bgInfoSubtle','100':'blue100','200':'blue100','600':'iconInfo','700':'textInfo','800':'textInfo'},
 'lightBlue': {'200':'blue100'},
}
BLACK = {'black':'textPrimary','black87':'textPrimary','black54':'textSecondary','black45':'textMuted'}
pat = re.compile(r'Colors\.(grey|blueGrey|teal|cyan|green|red|orange|amber|blue|lightBlue|black87|black54|black45|black)\b(?:\.shade(\d+)|\[(\d+)\])?(!)?')
IMPORT = "import 'package:inventario_v2/core/theme/app_colors.dart';"
changed = {}
skipped = []
for f in list(root.glob('lib/features/**/presentation/**/*.dart')) + list(root.glob('lib/core/presentation/widgets/*.dart')):
    s = f.read_text(encoding='utf-8')
    n = 0
    def rep(m):
        global n
        name, sh1, sh2, bang = m.group(1), m.group(2), m.group(3), m.group(4)
        shade = sh1 or sh2
        if name in BLACK:
            if shade: return m.group(0)
            tok = BLACK[name]
        else:
            tok = M.get(name, {}).get(shade)
        if tok is None:
            skipped.append(f'{f.name}: {m.group(0)}'); return m.group(0)
        return f'AppColors.{tok}'
    new, cnt = pat.subn(rep, s)
    if new != s:
        if IMPORT not in new and 'app_colors.dart' not in new:
            # insert after last import line
            lines = new.split('\n')
            idx = max(i for i,l in enumerate(lines) if l.startswith('import '))
            lines.insert(idx+1, IMPORT)
            new = '\n'.join(lines)
        f.write_text(new, encoding='utf-8')
        changed[str(f.relative_to(root))] = cnt
print(len(changed), 'files,', sum(changed.values()), 'replacements')
print('skipped:', sorted(set(skipped)))
