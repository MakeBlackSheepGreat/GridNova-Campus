// 抓取新教务「学生选课」页的课程清单（含教学班）。用法见同目录 README。
//
// 依赖：browser-agent-control 的 edge CLI，在真实登录态的标签页里执行。
// 用法（PowerShell）：
//   $cli = 'C:\Users\876762330\.dsh\skills\browser-agent-control\scripts\edge.mjs'
//   node $cli nav 'https://jwxt.swust.edu.cn/xsxk/zzxkyzb_cxZzxkYzbIndex.html?gnmkdm=N253512&layout=default' --tab <tabId>
//   node $cli eval '(function(){...点击页签...})()' --tab <tabId>
//   node $cli eval '(function(){...点查询...})()' --tab <tabId>
//   循环执行 crawl-step，直到 acc 不再增长

// step 1：切页签（code: 01=主修必修 / 91=主修限选 / 10=素质选修 / 05=体育项目）
(function (code) {
  var a = document.querySelector('a[id^=tab_kklx_' + code + '_]');
  if (a) a.click();
  return JSON.stringify({ clicked: !!a, code: code });
})

// step 2：点「查询」按钮（坐标法，页面宽度 1438 时在右上角）
//   node $cli cdp Input.dispatchMouseEvent '{"type":"mousePressed","x":1371,"y":137,"button":"left","clickCount":1}' --tab <tabId>
//   node $cli cdp Input.dispatchMouseEvent '{"type":"mouseReleased","x":1371,"y":137,"button":"left","clickCount":1}' --tab <tabId>

// step 3：分批抓取（每批 3 门，避免单次调用超时）
(async function () {
  function sleep(ms) { return new Promise(function (r) { setTimeout(r, ms); }); }
  var start = Number(window.__start || 0);
  var pane = document.querySelector('.tab-pane.active') || document.getElementById('innerContainer');
  var all = pane ? Array.prototype.slice.call(pane.querySelectorAll('div.panel.panel-info')) : [];
  var picked = [];
  for (var i = 0; i < all.length; i++) {
    if (/^\([A-Z0-9]+\)/.test((all[i].innerText || '').trim())) picked.push(all[i]);
  }
  var out = [];
  for (var k = start; k < Math.min(start + 3, picked.length); k++) {
    var p = picked[k];
    var h = p.querySelector('.kc_head');
    if (h && (p.innerText || '').indexOf('操作') < 0) { h.click(); await sleep(800); }
    var codeM = (p.innerText || '').match(/^\(([A-Z0-9]+)\)/);
    var nameEl = p.querySelector('.kcmc a');
    var xfEl = p.querySelector('[id^=xf_]');
    out.push({
      code: codeM ? codeM[1] : '',
      name: nameEl ? (nameEl.textContent || '').trim() : '',
      credit: xfEl ? (xfEl.textContent || '').trim() : '',
      text: (p.innerText || '').replace(/\s+/g, ' ').trim().slice(0, 1500),
    });
  }
  window.__all = (window.__all || []).concat(out);
  window.__start = start + 3;
  return JSON.stringify({ start: start, got: out.length, total: picked.length, acc: window.__all.length });
})

// step 4：导出（写到本地文件后再跑 build/parse-electives.js 解析）
//   node $cli eval 'JSON.stringify(window.__all||[])' --tab <tabId> > build/crawl-<tab>.json
