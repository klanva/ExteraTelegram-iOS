const {webkit}=require('playwright'),fs=require('fs'), assert=require('node:assert/strict');
const swift=fs.readFileSync(require('node:path').resolve(__dirname, '../..')+'/Swiftgram/ExteraKit/Sources/ExteraPluginWorker.swift','utf8');
const html=swift.split('web.loadHTMLString("""')[1].split('"""')[0].trim();
const driver=swift.split('static let driver = #"""')[1].split('"""#')[0];
(async()=>{
const browser=await webkit.launch({headless:true});
try {
const p=await browser.newPage();
p.on('pageerror',err=>console.error(err.message));
await p.setContent(html);
const run=(source,input,schema=false)=>p.evaluate('(async ({source,input,schema,options})=>{'+driver+'})('+JSON.stringify({source,input,schema,options:{a:'fox'}})+')');
const code='function onSendMessage(t){return getSetting("a","none")+t} function createSettings(){return [{key:"a"}]}';
assert.equal(await run(code,"!"),"fox!");
assert.equal(await run(code,"",true),'[{"key":"a"}]');
assert.equal(await run('function onSendMessage(t){throw Error("x")}',"test"),null);
assert.equal(await run('function onSendMessage(t){return "a".repeat(33000)}',"test"),null);
assert.equal(await run('function onSendMessage(t){return 1}',"test"),null);
let start=Date.now();
assert.equal(await run('function onSendMessage(t){while(true){}}',"test"),null);
console.log("Timeout confirmed",Date.now()-start,"ms");
start=Date.now();
for(let i=0;i<50;i++) assert.equal(await run(code,String(i)),"fox"+i);
console.log("50 sequential worker runs OK in",Date.now()-start,"ms");
}finally{await browser.close()}
})().catch(err=>{console.error(err);process.exitCode=1});