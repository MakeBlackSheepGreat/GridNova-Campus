#!/usr/bin/env python3
"""生成中文日程语料的骨架。

## 为什么用模板组合而不是手写

10 万条手写不可能。但这个场景的**表达空间其实是有限的**：

    时间 + 动作 + 地点 + 提醒

四个槽位各自只有几十种说法，组合起来就是几十万种。用模板组合
能覆盖绝大多数真实说法，而且**标注天然正确**（生成时就知道每个槽
位是什么）。

## 为什么不能只靠模板

模板生成的数据分布和真实用户输入不一样——真实的人会省略、会倒装、
会加口头禅。所以后续要掺真实语料。

这里先做模板部分，作为**冷启动**。

## 输出格式

BIO 标注，可以直接训 TinyBERT / BERT 的联合意图+槽位模型：

    {
      "text": "明天下午三点去二食堂吃饭",
      "intent": "create_event",
      "slots": [[0,2,"TIME"],[2,4,"TIME"],[4,6,"TIME"],[7,10,"PLACE"],[10,12,"ACTION"]]
    }

意图只有两类：
    create_event   新建日程
    query_exam     查考试
"""

import itertools
import json
import random
import sys

# ── 时间表达 ────────────────────────────────────────────────
#
# 每个元素是 (说法, 归一化值)。归一化值用来校验标注是否合理，
# 训练时不用——训练只用 BIO 标签。

DAYS = [
    # 「今早」「今晚」「明早」属于 SLOTS（含时段），不能放这里——
    # 放这里会和后面的时段叠加，造出「后天今晚」这种病句。
    ("今天", "D0"), ("今日", "D0"), ("今儿", "D0"),
    ("明天", "D1"), ("明日", "D1"), ("明儿", "D1"),
    ("后天", "D2"), ("后日", "D2"),
    ("大后天", "D3"),
]

WEEKDAYS = []
for wd, cn in enumerate("一二三四五六日"):
    WEEKDAYS.append((f"周{cn}", f"W{wd+1}"))
    WEEKDAYS.append((f"星期{cn}", f"W{wd+1}"))
    WEEKDAYS.append((f"礼拜{cn}", f"W{wd+1}"))
    WEEKDAYS.append((f"下周{cn}", f"N{wd+1}"))
    WEEKDAYS.append((f"下星期{cn}", f"N{wd+1}"))

# 相对时间（用于截止日期场景：「月底前」「下个月前」）
REL_DAYS = ["下个月", "月底", "这周", "本周", "下周", "学期末", "放假前",
            "年底", "月初", "月中", "周五前", "这周末"]

SLOTS = [
    ("上午", "AM"), ("早上", "AM"), ("早晨", "AM"), ("早", "AM"),
    ("中午", "NOON"), ("正午", "NOON"),
    ("下午", "PM"), ("午后", "PM"),
    ("傍晚", "EVE"), ("晚上", "NIGHT"), ("夜里", "NIGHT"), ("今晚", "NIGHT"),
    ("明早", "AM"), ("明晚", "NIGHT"), ("今早", "AM"),
]

HOURS_CN = ["一", "两", "三", "四", "五", "六", "七", "八", "九", "十",
            "十一", "十二"]
HOURS_NUM = [str(i) for i in range(1, 13)]

MINUTES = [("", 0), ("半", 30), ("一刻", 15), ("三刻", 45)]


def clock_forms():
    """生成所有「几点几分」的说法。"""
    out = []
    for i, cn in enumerate(HOURS_CN, 1):
        out.append((f"{cn}点", f"H{i}"))
        out.append((f"{cn}点钟", f"H{i}"))
        out.append((f"{i}点", f"H{i}"))
        out.append((f"{i}:00", f"H{i}"))
        for suf, _m in MINUTES[1:]:
            out.append((f"{cn}点{suf}", f"H{i}"))
            out.append((f"{i}点{suf}", f"H{i}"))
    return out


CLOCKS = clock_forms()


def hhmm_forms():
    """24 小时制写法，如 15:30。"""
    out = []
    for h in range(0, 24):
        for m in (0, 15, 30, 45):
            out.append((f"{h:02d}:{m:02d}", f"H{h}M{m}"))
    return out


HHMM = hhmm_forms()

# ── 动作 ────────────────────────────────────────────────────
ACTIONS = [
    "开会", "开班会", "开会讨论", "交作业", "交实验报告", "交材料",
    "上课", "听课", "补课", "答疑",
    "吃饭", "吃午饭", "吃晚饭", "聚餐", "喝咖啡", "喝奶茶",
    "跑步", "打球", "健身", "游泳", "踢球",
    "自习", "复习", "预习", "背书", "写作业", "写论文", "改论文",
    "做实验", "做课设", "做项目", "答辩", "汇报", "面试",
    "取快递", "寄快递", "买东西", "洗澡", "理发",
    "看病", "体检", "拿药",
    "找导师", "找老师", "碰一下", "聊一下", "讨论方案",
    "参加讲座", "听报告", "参加活动", "志愿服务",
    "签到", "打卡", "值日", "搬东西",
]

# 带「去/在/到」的动作，生成时用得上
VERBS = ["去", "在", "到", "往"]

# ── 地点 ────────────────────────────────────────────────────
PLACES = [
    "图书馆", "老图书馆", "新图书馆", "自习室", "研习室",
    "一食堂", "二食堂", "三食堂", "四食堂", "清真食堂", "教工食堂",
    "操场", "体育馆", "体育场", "篮球场", "足球场", "游泳馆",
    "教学楼", "实验楼", "办公楼", "行政楼", "主楼",
    "活动中心", "大礼堂", "报告厅", "会议中心",
    "宿舍", "公寓", "寝室", "医务室", "校医院",
    "东八", "东九", "西三", "西五", "南苑", "北苑",
    "东1-101", "东2-305", "东9-348", "西3-201", "西5-410",
    "计算机学院", "材料学院", "信控学院", "外国语学院",
    "校门口", "大门口", "广场", "中心广场",
]

# ── 提醒 ────────────────────────────────────────────────────
REMINDERS = [
    "", "", "", "", "",  # 大部分人不提提醒
    "提前五分钟提醒我", "提前十分钟提醒", "提前半小时提醒我",
    "提前一小时提醒", "提前一天提醒我", "到时候提醒我一下",
    "别忘了提醒我", "记得提醒我", "不用提醒", "别提醒我",
]

# ── 句式模板 ────────────────────────────────────────────────
#
# {t} 时间  {p} 地点  {a} 动作  {r} 提醒
# 每个模板产出 (文本, 各槽位在该文本里的值)
TEMPLATES = [
    "{t}{a}",                       # 明天下午三点开会
    "{t}去{p}{a}",                  # 明天下午三点去二食堂吃饭
    "{t}在{p}{a}",                  # 明天下午三点在图书馆自习
    "{t}到{p}{a}",
    "{t}跟导师在{p}{a}",
    "{a}",                          # 开会（无时间）
    "去{p}{a}",
    "在{p}{a}",
    "{t}{a}，{r}",
    "{t}去{p}{a}，{r}",
    "帮我记一下{t}{a}",
    "提醒我{t}{a}",
    "提醒我{t}去{p}{a}",
    "记得{t}{a}",
    "{t}要{a}",
    "{t}得{a}",
    "{t}有{a}",
    "{t}安排{a}",
    "我{t}{a}",
    "{t}{p}{a}",                    # 明天下午三点二食堂吃饭
    # 极简形式：没有介词、没有时间。
    #
    # 口语里非常常见——「东八开会」「图书馆自习」。
    # 训练集里原来只有「去东八开会」这种带介词的，模型学不到
    # 「东八」单独出现时是地点，会把「东」判成时间（因为「东」
    # 在「东西」里出现过）。
    "{p}{a}",
    "{p}{a}，{r}",
    # 截止日期句式。
    #
    # 混合 CMPA 真实语料后，模型把「下周三之前把实验报告交了」判成了
    # other——因为 CMPA 的 other 里有大量「XX 之前」的查询句
    # （「下个月前交材料吗」这类），把「之前」这个信号带偏了。
    #
    # 这里显式补上「截止日期」这个子类。
    "{t}之前{a}",
    "{t}前{a}",
    "{t}之前把{a}",
    "{t}前把{a}",
    "{t}以前{a}",
    "{t}之前要{a}",
    "{t}之前得{a}",
    "在{t}之前{a}",
    "赶在{t}之前{a}",
    "{t}之前{a}，{r}",
]

# 考试查询。数量必须够——去重之后如果只有十几条，
# 模型学不会这个意图。
# 学科词。要多——这是组合空间的主要来源。
EXAM_SUBJECTS = [
    "", "高数", "高等数学", "大学英语", "英语", "线性代数", "概率论",
    "数理统计", "数据结构", "计算机组成", "计算机组成原理", "操作系统",
    "计算机网络", "数据库", "软件工程", "大学物理", "物理", "思修",
    "思想道德与法治", "毛概", "毛泽东思想和中国特色社会主义理论体系概论",
    "马克思主义基本原理", "中国近现代史纲要", "电路", "电路分析",
    "模拟电子技术", "数字电子技术", "信号与系统", "数字信号处理",
    "离散数学", "体育", "大学体育", "马克思", "近代史", "形势与政策",
    "大学化学", "工程制图", "材料力学", "理论力学", "化工原理",
    "生物化学", "微生物学", "管理学", "经济学", "会计学", "统计学",
    "python", "c语言", "java", "汇编语言", "编译原理", "算法",
]

EXAM_WHENS = [
    "什么时候", "什么时间", "几号", "哪天", "几点", "什么时候考",
]

EXAM_VERBS = [
    "考试", "考", "期末考", "期中考", "补考", "测验",
]

EXAM_TEMPLATES = [
    "下次{s}{v}是{w}",
    "下次{v}是{w}",
    "{s}{v}{w}",
    "最近的{v}",
    "{s}的{v}在{w}",
    "我下次{s}{v}在{w}",
    "还有多久{s}{v}",
    "最近有什么{v}",
    "查一下{s}{v}安排",
    "{s}{v}安排在哪看",
    "{v}安排",
    "什么时候{s}{v}",
    "{s}{v}还有几天",
    "帮我查{s}{v}时间",
    "{s}{v}在哪考",
    "{s}{v}什么时候考",
    "我想知道{s}{v}时间",
    "{s}{v}具体时间",
    "{s}{v}是哪天",
    "{s}什么时候{v}",
    "{s}在哪{v}",
    "{s}{v}还剩几天",
    "看看{s}{v}安排",
    "查{s}{v}",
    "{s}{v}时间查一下",
    "这学期{s}{v}安排",
    "{s}期末{v}时间",
    "{s}期中{v}什么时候",
]


# 自带日期的时段词。它们前面不能再接「今天/明天/后天/周X」。
SELF_DATED_SLOTS = ("今早", "今晚", "明早", "明晚", "昨早", "昨晚")

DATE_WORDS = ("今天", "今日", "今儿", "明天", "明日", "明儿",
              "后天", "后日", "大后天") + tuple(
    f"{p}{c}" for p in ("周", "星期", "礼拜", "下周", "下星期")
    for c in "一二三四五六日")


def is_consistent(text):
    """检查生成的句子有没有语义矛盾。

    模板组合很容易造出病句，而这些病句训进模型等于教它错误关联。
    宁可少几条，也不能脏。
    """
    # 「后天今晚」这类：自带日期的时段词前面又跟了日期
    import re as _re
    for s in SELF_DATED_SLOTS:
        i = text.find(s)
        if i > 0:
            head = text[:i]
            # 前面直接跟日期词（「后天今晚」）
            if any(head.endswith(d) for d in DATE_WORDS):
                return False
            # 前面是具体日期（「3月18日今晚」）
            if _re.search(r"\d{1,2}月\d{1,2}[日号]$", head):
                return False

    # 时段与小时矛盾
    import re as _re
    m = _re.search(r"中午(\d{1,2})", text)
    if m and not (11 <= int(m.group(1)) <= 13):
        return False
    m = _re.search(r"明早(\d{1,2})", text)
    if m and int(m.group(1)) > 12:
        return False
    m = _re.search(r"下午(\d{1,2}):", text)
    if m and int(m.group(1)) < 13:
        return False
    m = _re.search(r"晚上(\d{1,2}):", text)
    if m and int(m.group(1)) < 17:
        return False

    return True


def build_slot_spans(text, parts):
    """把各槽位的值定位到文本里的字符区间。"""
    spans = []
    cursor = 0
    for label, value in parts:
        if not value:
            continue
        idx = text.find(value, cursor)
        if idx < 0:
            idx = text.find(value)
        if idx < 0:
            return None  # 定位失败，丢弃这条
        spans.append([idx, idx + len(value), label])
        cursor = idx + len(value)
    return spans


def gen_time(rng):
    """生成一个时间表达，返回 (文本, 组成部件)。

    有 15% 概率返回空——日程里不是每句话都带时间，
    「东八开会」就是典型。
    """
    parts = []
    text = ""

    if rng.random() < 0.15:
        return "", []

    # 日期
    #
    # 「今早」「今晚」这类词本身已经含时段，后面不能再接时段或
    # 与之矛盾的小时——「后天今晚」「明早22:30」都是病句。
    day_implies_slot = None
    r = rng.random()
    if r < 0.55:
        d, dtag = rng.choice(DAYS)
        text += d
        parts.append(("TIME", d))
        if dtag.endswith("M"):
            day_implies_slot = "AM"
        elif d.endswith("晚"):
            day_implies_slot = "NIGHT"
    elif r < 0.85:
        w, _ = rng.choice(WEEKDAYS)
        text += w
        parts.append(("TIME", w))
    elif r < 0.90:
        m = rng.randint(1, 12)
        d = rng.randint(1, 28)
        s = f"{m}月{d}日"
        text += s
        parts.append(("TIME", s))
    elif r < 0.96:
        # 相对时间：「月底」「下个月」「学期末」——截止日期场景常用
        s = rng.choice(REL_DAYS)
        text += s
        parts.append(("TIME", s))

    # 时段与钟点必须语义相容。
    #
    # 之前各选各的，会造出「中午7点」「下午22:15」「夜里02:30」这种
    # 现实中没人说的组合——训进去等于教模型错误关联。
    #
    # 规则：先定时段，再从该时段的合法小时里挑钟点。
    slot = None          # 中文说法，如「下午」
    slot_tag = None      # 归一化标签，如 PM
    if rng.random() < 0.6:
        slot, slot_tag = rng.choice(SLOTS)

    # 每个时段允许的小时范围（24 小时制）
    RANGES = {
        "AM": (6, 11),      # 上午
        "NOON": (11, 13),   # 中午
        "PM": (13, 18),     # 下午
        "EVE": (17, 19),    # 傍晚
        "NIGHT": (19, 23),  # 晚上
    }

    # 钟点出现率提到 90%。
    #
    # 之前是 70%，但其中只有 5.9% 带「点」——大部分是 24 小时制的
    # 15:30。结果模型几乎没见过「三点」这种写法，遇到「三点开班会」
    # 会把「三」当地点（训练集里「三食堂」「三教」很常见）。
    clock_text = ""
    if rng.random() < 0.90:
        # 「X点」占 85%，24 小时制占 15%。
        #
        # 中文口语里绝大多数人说「三点」不说「15:00」。
        # 之前反过来了，导致模型不认识「X点」。
        if rng.random() < 0.85:
            if slot_tag is not None:
                lo, hi = RANGES[slot_tag]
                h = rng.randint(lo, hi)
            else:
                h = rng.randint(7, 22)
            # 12 小时制表述：超过 12 就减 12
            h12 = h if h <= 12 else h - 12
            cn = HOURS_CN[h12 - 1] if h12 >= 1 else "一"
            m = rng.choice(["", "", "", "半", "一刻", "三刻"])
            if m == "" and rng.random() < 0.25:
                m = f"{rng.choice([5, 10, 20, 25, 40, 50])}分"
            clock_text = f"{cn}点{m}"
        else:
            if slot_tag is not None:
                lo, hi = RANGES[slot_tag]
                h = rng.randint(lo, hi)
            else:
                h = rng.randint(7, 22)
            mm = rng.choice([0, 15, 30, 45])
            clock_text = f"{h:02d}:{mm:02d}"

    if slot is not None:
        text += slot
        parts.append(("TIME", slot))
    if clock_text:
        text += clock_text
        parts.append(("TIME", clock_text))

    return text, parts


# 非日程句子。模型必须学会「这不是让我建日程」——
# 否则「你好」「今天天气怎么样」都会被判成建日程。
# 非日程句子。
#
# 分两类，都要覆盖：
#   1. 闲聊/问答——完全不相干
#   2. 疑问句——像在问事，但不是让我建日程
#
# 第二类最关键：模型很容易把「图书馆几点关门」当成建日程，
# 因为里面有地点和时间词。
NEGATIVE_TEMPLATES = [
    # 寒暄
    "你好", "您好", "在吗", "哈喽", "hi", "hello", "早上好", "晚上好",
    "谢谢", "谢谢你", "好的", "嗯", "知道了", "收到", "明白了",
    "再见", "拜拜", "晚安",
    # 自我认知
    "你叫什么", "你是谁", "你能做什么", "你会什么", "你是什么模型",
    # 天气/时间
    "今天天气怎么样", "明天会下雨吗", "外面冷不冷", "今天几号",
    "现在几点了", "今天星期几", "明天天气如何", "气温多少度",
    # 疑问（最容易误判的一类）
    "{p}几点关门", "{p}在哪", "{p}怎么走", "{p}远不远",
    "{p}开放时间", "{p}有没有自习位",
    "成绩什么时候出", "绩点怎么算", "学分够了吗", "挂科了怎么办",
    "怎么选课", "选课什么时候", "转专业难吗", "保研要求",
    "食堂好吃吗", "宿舍几点熄灯", "网费怎么交", "快递在哪取",
    # 求助
    "帮我翻译一下", "这道题怎么做", "什么意思", "怎么用",
    "这个字怎么读", "帮我算一下", "帮我想个名字",
    # 状态
    "我饿了", "好累", "困了", "心情不好", "无聊", "有点烦",
    # 操作
    "打开设置", "返回", "取消", "确认", "退出", "上一页", "下一页",
    # 无具体内容的日程残句
    "帮我记一下", "记一下", "提醒我", "加个日程", "新建日程", "安排一下",
]

# 用在疑问模板里的名词
NEG_PLACES = ["图书馆", "食堂", "教学楼", "体育馆", "自习室", "机房",
              "快递站", "超市", "打印店", "澡堂", "校医院", "教务处"]

NEGATIVES = list(NEGATIVE_TEMPLATES)
for _t in NEGATIVE_TEMPLATES:
    if "{p}" in _t:
        for _p in NEG_PLACES:
            NEGATIVES.append(_t.format(p=_p))
# 去掉模板占位版本
NEGATIVES = [x for x in NEGATIVES if "{p}" not in x]


def gen_one(rng, idx):
    """生成一条语料。"""
    # 负样本：不是日程的句子，占比 12%
    if rng.random() < 0.12:
        return {"text": rng.choice(NEGATIVES), "intent": "other", "slots": []}

    # 查考试占比。
    #
    # 模板只有 14 种 × 16 学科 × 6 时间词 × 6 动词 ≈ 8000 种组合，
    # 去重后上限就在那儿。想让最终比例到 15-20%，抽样概率得给到 40%。
    if rng.random() < 0.40:
        tpl = rng.choice(EXAM_TEMPLATES)
        q = tpl.format(
            s=rng.choice(EXAM_SUBJECTS),
            v=rng.choice(EXAM_VERBS),
            w=rng.choice(EXAM_WHENS),
        )
        # 模板里空 subject 会留下多余空格/重复字，清一下
        q = q.replace("  ", " ").strip()
        return {"text": q, "intent": "query_exam", "slots": []}

    t_text, t_parts = gen_time(rng)
    a = rng.choice(ACTIONS)
    # 地点出现率提到 75%：日程里「去哪」是核心槽位，
    # 太少的话模型学不会。
    p = rng.choice(PLACES) if rng.random() < 0.75 else ""
    # 提醒只在带地点的句子里才常见，否则句子会很啰嗦
    r = rng.choice(REMINDERS) if rng.random() < 0.35 else ""

    tpl = rng.choice(TEMPLATES)
    text = tpl.format(t=t_text, p=p, a=a, r=r)

    # 按模板顺序拼部件
    parts = []
    # 用模板里占位符的顺序决定部件顺序
    order = []
    i = 0
    while i < len(tpl):
        if tpl[i] == "{":
            j = tpl.index("}", i)
            order.append(tpl[i + 1:j])
            i = j + 1
        else:
            i += 1

    for key in order:
        if key == "t":
            parts.extend(t_parts)
        elif key == "p":
            if p:
                parts.append(("PLACE", p))
        elif key == "a":
            parts.append(("ACTION", a))
        elif key == "r":
            if r:
                parts.append(("REMIND", r))

    if not is_consistent(text):
        return None

    spans = build_slot_spans(text, parts)
    if spans is None:
        return None

    return {"text": text, "intent": "create_event", "slots": spans}


def main():
    n = int(sys.argv[1]) if len(sys.argv) > 1 else 100000
    seed = int(sys.argv[2]) if len(sys.argv) > 2 else 42
    out = sys.argv[3] if len(sys.argv) > 3 else "tools/slu/data/synthetic.jsonl"

    rng = random.Random(seed)
    seen = set()
    rows = []
    attempts = 0
    cap = n * 20

    while len(rows) < n and attempts < cap:
        attempts += 1
        row = gen_one(rng, len(rows))
        if row is None:
            continue
        # 负样本不去重。
        #
        # 「你好」这种句子只有几十种说法，去重后会剩不下几条，
        # 而模型恰恰最需要见到大量负样本才不会把「今天天气怎么样」
        # 判成建日程。同一句话出现多次在训练里是正常的。
        #
        # 正样本必须去重——模板组合会产生大量完全相同的句子，
        # 不去重会让模型过拟合到模板。
        if row["intent"] != "other":
            if row["text"] in seen:
                continue
            seen.add(row["text"])
        rows.append(row)

    import os
    os.makedirs(os.path.dirname(out), exist_ok=True)
    with open(out, "w", encoding="utf-8") as f:
        for r in rows:
            f.write(json.dumps(r, ensure_ascii=False) + "\n")

    print(f"生成 {len(rows)} 条（尝试 {attempts} 次）→ {out}")

    # 统计
    from collections import Counter
    intents = Counter(r["intent"] for r in rows)
    labels = Counter(s[2] for r in rows for s in r["slots"])
    print("意图分布:", dict(intents))
    print("槽位分布:", dict(labels))
    lens = [len(r["text"]) for r in rows]
    print(f"文本长度: 最短 {min(lens)} 最长 {max(lens)} 平均 {sum(lens)/len(lens):.1f}")


if __name__ == "__main__":
    main()
