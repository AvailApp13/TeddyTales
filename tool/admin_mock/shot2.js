const { chromium } = require('playwright');
(async () => {
  const b = await chromium.launch();
  for (const f of ['sheet3', 'sheet4']) {
    const p = await b.newPage({ viewport: { width: 1480, height: 900 }, deviceScaleFactor: 2 });
    await p.goto('file://' + __dirname + '/' + f + '.html');
    await p.waitForTimeout(700);
    await p.screenshot({ path: __dirname + '/' + f + '.png', fullPage: true });
  }
  await b.close();
})();
