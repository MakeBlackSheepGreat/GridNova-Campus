import zipfile, collections, os
z = zipfile.ZipFile('build/app/outputs/flutter-apk/app-release.apk')
rows = []
for i in z.infolist():
    if i.filename.startswith('lib/arm64-v8a/'):
        rows.append((i.file_size, os.path.basename(i.filename)))
rows.sort(reverse=True)
print('arm64 原生库:', f'{sum(r[0] for r in rows)/1048576:.1f} MB')
for sz, n in rows[:14]:
    print(f'  {sz/1048576:7.1f} MB  {n}')