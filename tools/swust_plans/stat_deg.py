import json
d = json.load(open('tools/swust_plans/courses_lower.json', encoding='utf-8'))
for p in d['plans']:
    cs = p['courses']
    deg = [c for c in cs if c.get('isDegree')]
    nul = sum(1 for c in cs if c.get('isDegree') is None)
    print(f"{p['major']}: {len(cs)} 门, 学位课 {len(deg)}, 无标记 {nul}")
    for c in deg[:5]:
        print('   ★', c['name'], c['credits'])