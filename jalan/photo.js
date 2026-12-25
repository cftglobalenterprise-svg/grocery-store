// 照片工具：读拍摄时间（EXIF），再压缩成小图
(function(){
function parseTiff(v,t){const le=v.getUint16(t)===0x4949;const g16=x=>v.getUint16(x,le),g32=x=>v.getUint32(x,le);if(g16(t+2)!==42)return null;
 const readIfd=off=>{const ents={};if(t+off+2>v.byteLength)return ents;const n=g16(t+off);for(let i=0;i<n;i++){const e=t+off+2+i*12;if(e+12>v.byteLength)break;ents[g16(e)]={count:g32(e+4),val:e+8}}return ents};
 const str=en=>{const off=en.count>4?t+g32(en.val):en.val;let s='';for(let i=0;i<en.count-1&&off+i<v.byteLength;i++)s+=String.fromCharCode(v.getUint8(off+i));return s};
 const ifd0=readIfd(g32(t+4));let dt=null;
 if(ifd0[0x8769]){const ex=readIfd(g32(ifd0[0x8769].val));if(ex[0x9003])dt=str(ex[0x9003]);else if(ex[0x9004])dt=str(ex[0x9004])}
 if(!dt&&ifd0[0x0132])dt=str(ifd0[0x0132]);
 const m=dt&&dt.match(/^(\d{4}):(\d{2}):(\d{2}) (\d{2}):(\d{2}):(\d{2})/);if(!m)return null;
 const d=new Date(+m[1],m[2]-1,+m[3],+m[4],+m[5],+m[6]);if(isNaN(d)||d.getFullYear()<2005||d.getTime()>Date.now()+864e5)return null;return d.toISOString()}
async function exifDate(file){try{const buf=await file.slice(0,262144).arrayBuffer();const v=new DataView(buf);if(v.byteLength<4||v.getUint16(0)!==0xFFD8)return null;let o=2;
 while(o+10<v.byteLength){const m=v.getUint16(o);if((m&0xFF00)!==0xFF00)break;const len=v.getUint16(o+2);if(m===0xFFE1&&v.getUint32(o+4)===0x45786966)return parseTiff(v,o+10);if(m===0xFFDA)break;o+=2+len}}catch(e){}return null}
async function shrink(file,max){max=max||1000;const url=URL.createObjectURL(file);try{const img=await new Promise((ok,no)=>{const i=new Image();i.onload=()=>ok(i);i.onerror=()=>no(new Error('这张照片打不开，请换一张'));i.src=url});
 const k=Math.min(1,max/Math.max(img.width,img.height)),w=Math.round(img.width*k),h=Math.round(img.height*k);
 const cv=document.createElement('canvas');cv.width=w;cv.height=h;const g=cv.getContext('2d');g.fillStyle='#fff';g.fillRect(0,0,w,h);g.drawImage(img,0,0,w,h);
 return await new Promise(ok=>cv.toBlob(ok,'image/jpeg',.8))}finally{URL.revokeObjectURL(url)}}
window.JalanPhoto={exifDate,shrink,parseTiff};
})();
