// 快递公司列表、猜快递、读条码（相机或照片）
(function(){
const COURIERS=[
 {k:'GDEX',n:'GDEX',url:'https://gdexpress.com/tracking/'},
 {k:'J&T',n:'J&T Express',url:'https://www.jtexpress.my/tracking'},
 {k:'Pos Laju',n:'Pos Laju',url:'https://tracking.pos.com.my/tracking'},
 {k:'Ninja Van',n:'Ninja Van',url:'https://www.ninjavan.co/en-my/tracking'},
 {k:'City-Link',n:'City-Link Express',url:'https://www.citylinkexpress.com/track-your-shipment/'},
 {k:'SPX',n:'Shopee Express (SPX)',url:'https://spx.com.my/'},
 {k:'DHL',n:'DHL',url:'https://www.dhl.com/discover/en-my/ship-with-dhl/track'},
 {k:'Flash',n:'Flash Express',url:'https://www.flashexpress.my/'},
 {k:'其他',n:'其他快递',url:''},
 {k:'自己送',n:'自己送 / 顾客自取',url:''}
];
function courierOf(name){name=String(name||'').trim().toLowerCase();return COURIERS.find(c=>c.k.toLowerCase()===name||c.n.toLowerCase()===name)||null}
// 只猜有把握的格式，猜不到就不填
function guess(code){const c=String(code||'').toUpperCase().replace(/\s/g,'');
 if(/^[A-Z]{2}\d{9}MY$/.test(c))return 'Pos Laju';
 if(/^NV[A-Z0-9]{6,}$/.test(c))return 'Ninja Van';
 if(/^SPX[A-Z0-9]{6,}$/.test(c))return 'SPX';
 return ''}
// 一张面单上常有好几个条码：挑最像单号的
function pick(list){const xs=[...new Set((list||[]).map(s=>String(s||'').trim().replace(/\s/g,'')).filter(Boolean))];
 const ok=xs.filter(s=>/^[A-Za-z0-9-]{8,30}$/.test(s));
 return ok.find(s=>guess(s))||ok.sort((a,b)=>b.length-a.length)[0]||''}
let zx=null;
function loadZx(){if(window.ZXing)return Promise.resolve(window.ZXing);if(zx)return zx;
 zx=new Promise((ok,no)=>{const s=document.createElement('script');s.src='https://unpkg.com/@zxing/library@0.21.3/umd/index.min.js';s.onload=()=>window.ZXing?ok(window.ZXing):no(new Error('条码工具载入失败'));s.onerror=()=>{zx=null;no(new Error('条码工具载入失败，请检查网络'))};document.head.appendChild(s)});return zx}
async function native(){try{if(!('BarcodeDetector' in window))return null;const f=await BarcodeDetector.getSupportedFormats();if(!f||!f.length)return null;return new BarcodeDetector({formats:f.filter(x=>x!=='unknown')})}catch(_){return null}}
// 从照片读条码
async function fromFile(file){const url=URL.createObjectURL(file);try{
  const img=await new Promise((ok,no)=>{const i=new Image();i.onload=()=>ok(i);i.onerror=()=>no(new Error('照片打不开'));i.src=url});
  const det=await native();
  if(det){try{const r=await det.detect(img);const c=pick(r.map(x=>x.rawValue));if(c)return c}catch(_){}}
  const Z=await loadZx();const hints=new Map();hints.set(Z.DecodeHintType.TRY_HARDER,true);
  const rd=new Z.BrowserMultiFormatReader(hints);
  // 先原图，再缩小一点再试（大照片有时反而读不到）
  for(const k of [1,.6,.35]){try{const cv=document.createElement('canvas'),w=Math.round(img.width*k),h=Math.round(img.height*k);cv.width=w;cv.height=h;cv.getContext('2d').drawImage(img,0,0,w,h);
    const r=await rd.decodeFromImageUrl(cv.toDataURL('image/jpeg',.9));const c=pick([r.getText()]);if(c)return c}catch(_){}}
  return ''}finally{URL.revokeObjectURL(url)}}
// 用相机扫：返回 stop()
async function camera(video,onCode,onErr){let stopped=false,stream=null,rd=null;
 const stop=()=>{stopped=true;try{rd&&rd.reset()}catch(_){}try{stream&&stream.getTracks().forEach(t=>t.stop())}catch(_){}};
 try{
  const det=await native();
  if(det){stream=await navigator.mediaDevices.getUserMedia({video:{facingMode:{ideal:'environment'}},audio:false});video.srcObject=stream;video.setAttribute('playsinline','');await video.play();
   const loop=async()=>{if(stopped)return;try{const r=await det.detect(video);const c=pick(r.map(x=>x.rawValue));if(c){stop();onCode(c);return}}catch(_){}setTimeout(loop,180)};loop();return stop}
  const Z=await loadZx();rd=new Z.BrowserMultiFormatReader();
  await rd.decodeFromConstraints({video:{facingMode:{ideal:'environment'}}},video,(res)=>{if(stopped||!res)return;const c=pick([res.getText()]);if(c){stop();onCode(c)}});
  return stop}catch(e){stop();onErr&&onErr(e&&e.name==='NotAllowedError'?'没有相机权限。请在浏览器允许使用相机，或改用「面单照片」。':e&&(e.name==='NotFoundError'||e.name==='OverconstrainedError'||/not found|no device/i.test(e.message||''))?'这台机器没有相机。可以按「在电脑上？用手机扫」，或者选一张面单照片。':'打不开相机：'+(e.message||e));return stop}}
window.JalanScan={COURIERS,courierOf,guess,pick,fromFile,camera};
})();
