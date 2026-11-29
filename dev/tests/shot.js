const { chromium } = require('playwright');
(async () => {
  const b = await chromium.launch();
  const p = await b.newPage({ viewport: { width: 1340, height: 680 }, deviceScaleFactor: 1 });
  for (const n of process.argv.slice(2)) {
    await p.goto('file://' + __dirname + '/render/' + n + '.html');
    await p.screenshot({ path: __dirname + '/render/' + n + '.png' });
  }
  await b.close();
})();
