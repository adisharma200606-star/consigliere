const {chromium}=require('playwright-core');
const fs=require('fs');
(async()=>{
 const [mode,...rest]=process.argv.slice(2);
 const b=await chromium.launch({executablePath:'/Users/adi/Library/Caches/ms-playwright/chromium-1248/chrome-mac-arm64/Google Chrome for Testing.app/Contents/MacOS/Google Chrome for Testing'});
 const p=await b.newPage({viewport:{width:1280,height:800},deviceScaleFactor:1});
 await p.goto('file://'+__dirname+'/film.html');await p.waitForTimeout(300);
 if(mode==='stills'){for(const t of rest){await p.evaluate(t=>seek(+t),t);await p.screenshot({path:`still-${t}.png`});}}
 else{fs.mkdirSync('frames',{recursive:true});const fps=30,dur=27;for(let i=0;i<fps*dur;i++){await p.evaluate(t=>seek(t),i/fps);await p.screenshot({path:`frames/f${String(i).padStart(4,'0')}.png`});}}
 await b.close();
})();
