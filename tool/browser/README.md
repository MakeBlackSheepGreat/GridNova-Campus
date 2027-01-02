# 抓取「学生选课」课程清单（素质选修课 / 体育项目）

## 为什么单独做成脚本

这份数据**只在选课期可见**，而且列表要「切页签 → 点查询 → 逐门展开」才出来，
直接请求页面 HTML 或接口都拿不到（接口需要页面会话里的隐藏 token）。
所以把可重跑的操作步骤固定下来，下个轮次/学期照着跑一遍即可刷新。

## 步骤

1. 确保浏览器已登录教务，取一个标签页 id（`edge tabs`）。
2. 打开选课页：
   `https://jwxt.swust.edu.cn/xsxk/zzxkyzb_cxZzxkYzbIndex.html?gnmkdm=N253512&layout=default`
3. 切页签（`crawl_swust_electives.js` 的 step 1）：
   | code | 页签 |
   | --- | --- |
   | `01` | 主修（必修） |
   | `91` | 主修专业（限选） |
   | `10` | 素质选修课 |
   | `05` | 体育项目 |
4. 点「查询」（step 2 的两条 CDP 命令）。
5. 循环 step 3，每次 3 门，直到返回的 `acc` 不再增长。
6. `JSON.stringify(window.__all||[])` 导出为 `build/crawl-<tab>.json`。
7. 跑 `node build/parse-electives.js`（见仓库根 `build/`，或在 git 历史里取），
   生成 `assets/swust/electives/swust-electives-<学期>.json`。

## 已知边界（2027-01-02 实测）

- 「素质选修课」页签在本轮次只回 **10 门 / 10 个教学班**；「体育项目」10 门铺开成 **102 个教学班**。
- 页面上没有分页控件；4 个下拉是「志愿/调剂」，不是课程分类。
- 「点此查看更多」属于右侧已选列表，不是课程清单。
- 接口 `zzxkyzb_cxZzxkYzbPartDisplay.html` 直接 POST 会返回 38 字节空结果——需要页面会话里的 token，
  所以只能走 UI。

## 产出

- 数据：`assets/swust/electives/swust-electives-<学期>.json`（schemaVersion 2）
- 说明：`docs/acceptance/swust-electives-<学期>.md`
- 应用入口：设置 → 数据与备份 → 校本内置数据
