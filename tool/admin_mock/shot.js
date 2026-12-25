const { chromium } = require('playwright');
(async () => {
  const b = await chromium.launch();
  for (const [f, w] of [['sheet1', 1480], ['sheet2', 1960]]) {
    const p = await b.newPage({ viewport: { width: w, height: 900 }, deviceScaleFactor: 2 });
    await p.goto('file://' + __dirname + '/' + f + '.html');
    await p.waitForTimeout(600);
    await p.screenshot({ path: __dirname + '/' + f + '.png', fullPage: true });
  }
  await b.close();
})();
