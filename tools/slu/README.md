# 中文日程 SLU 模型

意图分类 + 槽位标注的联合模型，替代 LLM 做日程解析。

## 为什么不用 LLM

查过 BFCL v3 完整榜单：**1B 以下的模型，工具调用准确率天花板 50%**。

| 模型 | BFCL 准确率 |
|---|---|
| Qwen3 4B Thinking | 71.2 |
| Qwen2.5 3B | 50.4 |
| Qwen3 0.6B | 46.4 |
| LFM2.5-350M | 44.1 |
| Gemma 3 1B IT | 16.6 |

而 CMPA-SLU（中文手机助手基准）显示，连 7B 模型的槽位 F1 也只有 86%。

**换 LLM 换不出质变。** 但意图分类 + 槽位标注是**判别式任务**，
不需要生成——15.8M 参数的 BERT-tiny 就够，而且又快又小。

## 数据

`data/synthetic.jsonl`，10 万条，模板组合生成。

格式：

```json
{"text": "明天下午三点去二食堂吃饭",
 "intent": "create_event",
 "slots": [[0,2,"TIME"],[2,4,"TIME"],[4,6,"TIME"],[7,10,"PLACE"],[10,12,"ACTION"]]}
```

分布：

```
意图  create_event 88196 / query_exam 11804
槽位  TIME 181148 / ACTION 88196 / PLACE 30838 / REMIND 2338
```

## 生成时避开的坑

模板组合很容易造病句，而这些病句训进模型等于教它错误关联。
生成器里加了 `is_consistent()` 做语义校验：

| 病句 | 原因 |
|---|---|
| 中午7点 | 中午只能是 11-13 点 |
| 明早22:30 | 早上的小时超了 |
| 下午15:30 | 下午从 13 点起 |
| 后天今晚 | 时段词自带日期，前面不能再接日期 |
| 3月18日今晚 | 同上，具体日期也不行 |

**宁可少几条，也不能脏。**

## 用法

```sh
# 生成语料
python tools/slu/gen_corpus.py 100000 42 tools/slu/data/synthetic.jsonl

# 检查数据（不训练）
python tools/slu/train.py --dry-run

# 训练
python tools/slu/train.py --epochs 5
```

## 模型结构

```
BERT-tiny 编码器（4 层 312 hidden，15.8M 参数）
  ├─ 意图头：CLS 池化 → 2 分类
  └─ 槽位头：逐字 → 9 分类（BIO）
```

两个 loss 相加联合训练。中文 BERT 是字级 tokenizer，不需要分词。

## 预期效果

参考 TinyBERT-FAN 论文（同架构，联合意图+槽位）：

```
66.8 ms / 句（Jetson Nano 5W）
15 句 / 秒
比基线提升 2%+ 语义准确率
```

手机上应该更快。模型体积 62 MB（fp32）/ 16 MB（int8）。

