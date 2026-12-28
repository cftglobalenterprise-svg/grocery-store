/* 有新版本就自动换成新版本（GitHub 会让手机暂存旧网页大约 10 分钟） */
(function(){var BUILD='20261228a';function chk(){try{fetch('version.txt?t='+Date.now(),{cache:'no-store'}).then(function(r){return r.ok?r.text():''}).then(function(t){t=(t||'').trim();if(!t||t===BUILD)return;var k='jalan-upd-'+t;try{if(sessionStorage.getItem(k))return;sessionStorage.setItem(k,'1')}catch(_){}
 if(document.querySelector('#ov.open, .ov.open'))return;var u=new URL(location.href);u.searchParams.set('_v',t);location.replace(u.toString())}).catch(function(){})}catch(_){}}
 if(typeof fetch==='function'&&typeof location!=='undefined'&&/^https?:/.test(location.protocol||'')){setTimeout(chk,3000);setInterval(chk,120000)}})();
{
const C=window.JALAN||{};
const MODE=document.body.dataset.mode==='admin'?'admin':'merchant';
const $=i=>document.getElementById(i);
const esc=s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const app=$('app'),ov=$('ov'),sheet=$('sheet');
const COLORS=['#2f7a4f','#1d5fa8','#e2384d','#b5487a','#7a4fc0','#d9731e','#c79a12','#0f8a8a','#5a4636','#2b2f36'];
const DECOR=[['grocery','蔬果杂货'],['print','印刷文具'],['toys','公仔手作'],['flower','花和盆栽'],['food','小吃饮料'],['gift','礼物杂货']];
const STATUS={pending:'待审核',approved:'已上架',rejected:'未通过',removed:'已移除'};
const isHex=c=>/^#[0-9a-fA-F]{6}$/.test(c);
function tint(hex,t){const n=parseInt(hex.slice(1),16),r=n>>16,g=n>>8&255,b=n&255,m=x=>Math.round(x+(255-x)*t);return '#'+[m(r),m(g),m(b)].map(x=>x.toString(16).padStart(2,'0')).join('')}
function signCss(m){const c=isHex(m.color)?m.color:'#2f7a4f';return m.sign_style==='dark'?`background:${c};color:#fff`:`background:${tint(c,.86)};color:${c}`}
function normWa(v){let d=String(v||'').replace(/\D/g,'');if(d.startsWith('0'))d='6'+d;return d.slice(0,15)}
function fmtWa(d){return d?'+'+d:''}

if(!C.url||!C.key||!window.supabase){app.innerHTML='<div class="card">还没接上数据库：config.js 里的 Supabase 网址和 key 还没填。</div>';throw new Error('no config')}
const sb=window.supabase.createClient(C.url,C.key);
let me=null,admin=false,stalls=[],view='shops',orders=[],newCount=0;
const OST={new:'新订单',accepted:'已接单',packing:'打包中',shipped:'已寄出',delivered:'已送达',done:'已完成',cancelled:'已取消'};
const OCHIP={new:'pending',accepted:'demo',packing:'demo',shipped:'demo',delivered:'demo',done:'approved',cancelled:'rejected'};
const OSTEP={new:'已下单',accepted:'已接单',packing:'打包中',shipped:'已寄出',delivered:'已送达',done:'已完成',cancelled:'已取消'};
const REWARDS=[['flag','彩旗',1,'招牌上方挂一串彩色小旗'],['lantern','红灯笼',3,'摊位两边各挂一个会亮的红灯笼'],['plant','门口盆栽',5,'摊位门口放两盆开花的盆栽'],['gold','金色招牌框',10,'招牌四周加金色边框'],['neon','霓虹灯招牌',20,'招牌外面一圈会闪的霓虹灯'],['star','人气之星',50,'帐篷顶上一颗会转的大星星']];
const PRESET={accepted:['收到你的订单了，我们马上准备','订单收到了，预购的会尽快开始做'],packing:['正在帮你打包，会包得很稳','打包好了，很快就寄出'],
 shipped:['已经寄出，大概 2 到 3 天到','已经寄出，单号在上面，可以按「去查件」'],delivered:['包裹已经送到，请查收','放在门口了，记得拿哦'],done:['谢谢光临，喜欢的话给我们一个好评','谢谢支持，期待下次再见']};
function orderLink(t){return location.href.split('?')[0].split('#')[0].replace(/[^/]*$/,'')+'order.html?t='+encodeURIComponent(t)}
function stepsHtml(o){const st=o.steps||[];if(!st.length)return '';return `<div class="note" style="margin-top:6px">${st.map(x=>`<div>${esc(OSTEP[x.s]||x.s)} · ${esc(when(x.at))}${x.by==='customer'?' · 顾客按了收到':''}${x.auto?' · 7 天到了自动完成':''}${x.note?' · '+esc(x.note):''}${x.photo?` · <a href="${esc(x.photo)}" target="_blank" rel="noopener">照片</a>${x.shot?'（实拍）':'（非实拍）'}`:''}</div>`).join('')}${o.courier||o.tracking?`<div>快递：${esc(o.courier)} ${esc(o.tracking)}</div>`:''}</div>`}
function when(t){const d=new Date(t);return d.toLocaleString('zh-CN',{month:'numeric',day:'numeric',hour:'2-digit',minute:'2-digit',hour12:false})}
function actBtn(o,st,label,ghost){return `<button class="btn${ghost?' ghost':''}" data-a="ostep" data-s="${st}" data-id="${esc(o.id)}">${label}</button>`}
function orderActs(o){const id=esc(o.id);let main='',hint='';
 if(o.status==='new')main=actBtn(o,'accepted','接单');
 else if(o.status==='accepted')main=actBtn(o,'packing','开始打包');
 else if(o.status==='packing')main=actBtn(o,'shipped','已寄出（快递）')+actBtn(o,'done','顾客自取 / 自己送到，已完成',true);
 else if(o.status==='shipped'){main=actBtn(o,'delivered','已送达');hint='顾客在订单页按「我收到了」就完成；寄出 7 天后没按，也会自动完成。'}
 else if(o.status==='delivered'){main=actBtn(o,'done','顾客确认收到了，已完成',true);hint='等顾客按「我收到了」；送达 7 天后会自动完成。'}
 const cancel=['new','accepted','packing'].includes(o.status)?`<button class="btn small red" data-a="ost" data-s="cancelled" data-id="${id}">取消订单</button>`:'';
 if(!main&&!cancel)return '';
 return `<div class="acts">${main}${hint?`<p class="note" style="margin:0">${hint}</p>`:''}${cancel?`<div class="acts-cancel">${cancel}</div>`:''}</div>`}
function orderCard(o,act){const its=(o.items||[]).map(i=>esc(i.name)+' × '+(+i.qty)+(i.price==null?'（报价）':'')+(i.pre?'（预购'+(i.lead?'，约 '+(+i.lead)+' 天':'')+'）':'')).join('<br>');const tel=String(o.customer_contact||'');const wa=tel.replace(/^\+/,'').replace(/^0/,'60');
 return `<div class="card"><p style="margin:0"><span class="chip ${OCHIP[o.status]||''}">${OST[o.status]||o.status}</span> <b>#${esc(o.no)}</b> · ${esc(o.merchant?.name||'')} · <small>${esc(when(o.created_at))}</small></p>
  <p style="margin:8px 0">${its}</p><p style="margin:0"><b>RM${(+o.total).toFixed(2).replace(/\.00$/,'')}</b>${o.has_quote?' + 要报价的项目':''}</p>
  <p class="note">${esc(o.customer_name||'顾客')} · <a href="tel:${esc(tel)}">${esc(tel)}</a> · <a href="https://wa.me/${esc(wa)}" target="_blank" rel="noopener">WhatsApp</a>${o.note?'<br>备注：'+esc(o.note):''}</p>
  ${stepsHtml(o)}
  ${act&&o.token&&o.status!=='cancelled'?`<a class="btn small ghost linkbtn" href="https://wa.me/${esc(wa)}?text=${encodeURIComponent('你好，这是你在金马伦小街的订单 #'+o.no+'，点开可以看进度：'+orderLink(o.token))}" target="_blank" rel="noopener">把订单进度链接发给顾客</a>`:''}
  ${act?orderActs(o):''}</div>`}
async function loadOrders(ids){try{await sb.rpc('orders_autodone')}catch(_){}let q=sb.from('orders').select('*,merchant:merchants(name)').order('created_at',{ascending:false}).limit(200);if(ids)q=q.in('merchant_id',ids.length?ids:['00000000-0000-0000-0000-000000000000']);const {data,error}=await q;orders=data||[];newCount=orders.filter(o=>o.status==='new').length;return error}

/* ---------- 弹窗 ---------- */
let stack=[];
function open(html){stack.push(html);sheet.innerHTML=html;ov.classList.add('open');document.body.style.overflow='hidden'}
function close(){stack.pop();if(stack.length){sheet.innerHTML=stack[stack.length-1];if(onBack)onBack()}else{ov.classList.remove('open');document.body.style.overflow='';render()}}
let onBack=null;
ov.addEventListener('click',e=>{if(e.target===ov)closeAll()});
function closeAll(){stack=[];ov.classList.remove('open');document.body.style.overflow='';render()}
const head=(t)=>`<div class="shd"><h3>${esc(t)}</h3><button class="x" data-a="close" aria-label="关闭">×</button></div>`;

/* ---------- 登录 ---------- */
let authTab='login';
function authView(msg,err){if(MODE==='admin')authTab='login';app.innerHTML=`<h2>${MODE==='admin'?'管理员登录':'商家登录'}</h2><div class="card">
 ${MODE==='admin'?'':`<div class="tabs"><button data-auth="login" class="${authTab==='login'?'on':''}">登录</button><button data-auth="signup" class="${authTab==='signup'?'on':''}">注册新账号</button></div>`}
 <form id="authF"><label for="em">邮箱</label><input id="em" type="email" autocomplete="email" required>
 <label for="pw">密码${authTab==='signup'?'（至少 6 位，自己记好）':''}</label><input id="pw" type="password" autocomplete="${authTab==='signup'?'new-password':'current-password'}" minlength="6" required>
 <button class="btn full">${authTab==='signup'?'注册':'登录'}</button></form>
 <p class="msg ${err?'err':''}" id="authMsg">${esc(msg||'')}</p></div>
 <p class="note">${MODE==='admin'?'只有管理员账号可以进来。商家请用<a href="merchant.html">商家后台</a>。':'注册以后，你可以在这里申请摊位、挂招牌、上架产品。审核通过、分到摊位后，你的摊位就会出现在小街上。'}</p>`}
app.addEventListener('click',e=>{const b=e.target.closest('[data-auth]');if(b){authTab=b.dataset.auth;authView()}});
app.addEventListener('submit',async e=>{if(e.target.id!=='authF')return;e.preventDefault();
 const email=$('em').value.trim(),password=$('pw').value,m=$('authMsg');m.className='msg';m.textContent='请稍等…';
 const r=authTab==='signup'?await sb.auth.signUp({email,password}):await sb.auth.signInWithPassword({email,password});
 if(r.error){m.className='msg err';m.textContent=authErr(r.error.message);return}
 if(authTab==='signup'&&!r.data.session){m.textContent='注册好了。请到邮箱点确认链接，再回来登录。';return}
 await boot()});
function authErr(t){if(/Invalid login/i.test(t))return '邮箱或密码不对';if(/already registered/i.test(t))return '这个邮箱已经注册过，请直接登录';if(/least 6/i.test(t))return '密码至少要 6 位';if(/rate limit/i.test(t))return '试太多次了，请过一会儿再试';return t}
$('outBtn').onclick=async()=>{try{await sb.auth.signOut({scope:'local'})}catch(_){}me=null;admin=false;$('outBtn').hidden=true;authView('已登出')};

/* ---------- 主画面 ---------- */
let mine=[],all=[];
async function loadStalls(){const {data}=await sb.from('stalls').select('no,merchant_id').order('no');stalls=data||[]}
async function render(){if(!me)return;
 await loadStalls();
 if(MODE==='admin'){if(!admin){app.innerHTML=`<h2>管理后台</h2><div class="card"><p>这个账号（${esc(me.email)}）不是管理员，进不了管理后台。</p><p class="note">商家请用<a href="merchant.html">商家后台</a>。要换账号，按右上角「登出」。</p></div>`;return}
  const {data,error}=await sb.rpc('admin_list_merchants');all=data||[];const adm=await sb.rpc('admin_list_admins');let fest={};try{const f=await sb.from('festival').select('*').eq('id',1).maybeSingle();fest=f.error?{err:/festival|relation|schema/i.test(f.error.message)?'节庆设定要先在 Supabase 跑 step8.sql 才能用。':f.error.message}:(f.data||{err:'要先在 Supabase 跑 step8.sql 才能用。'})}catch(e){fest={err:String(e.message||e)}}const oerr=await loadOrders(null);
  const grid=stalls.map(s=>{const m=all.find(x=>x.id===s.merchant_id);return `<div class="row"><div class="tx"><b>${s.no} 号 · ${m?esc(m.name):'开放进驻'}</b><small>${m?esc(m.owner_email||'没有店主'):'空摊位'}</small></div>${m?`<button class="btn small ghost" data-a="manage" data-id="${esc(m.id)}">管理</button>`:''}</div>`}).join('');
  const waiting=all.filter(m=>m.status==='pending');
  app.innerHTML=`<p class="note" style="margin:4px 2px 0">管理员：${esc(me.email)}</p>
   ${waiting.length?`<h2>等审核（${waiting.length}）</h2><div class="card">${waiting.map(m=>`<div class="row"><div class="tx"><b>${esc(m.name)}</b><small>${m.wanted_stall?'想要 '+m.wanted_stall+' 号 · ':''}${esc(m.owner_email||'')}</small></div><button class="btn small" data-a="manage" data-id="${esc(m.id)}">审核</button></div>`).join('')}</div>`:''}
   <h2>摊位一览</h2><div class="card">${grid}</div>
   <h2>订单</h2>${oerr?`<div class="card"><p class="note">要先在 Supabase 跑 step4.sql，这里才看得到订单。</p></div>`:`<div class="card">${stalls.map(s=>{const m=all.find(x=>x.id===s.merchant_id);if(!m)return '';const os=orders.filter(o=>o.merchant_id===m.id&&o.status!=='cancelled');return `<div class="row"><div class="tx"><b>${s.no} 号 · ${esc(m.name)}</b><small>${os.length} 单 · 新订单 ${os.filter(o=>o.status==='new').length} · 已完成 ${os.filter(o=>o.status==='done').length}</small></div><b>RM${os.reduce((a,o)=>a+(+o.total),0).toFixed(2).replace(/\.00$/,'')}</b></div>`}).join('')}<p class="note">不算已取消的订单，要报价的项目没有算进金额。</p></div>
   ${orders.slice(0,30).map(o=>orderCard(o,false)).join('')||'<p class="empty">还没有订单</p>'}`}
   <h2>所有商家</h2>${error?`<div class="card msg err">${esc(error.message)}</div>`:''}<div class="card">${all.length?all.map(m=>`<div class="row"><div class="tx"><b>${esc(m.name)} ${m.is_demo?'<span class="chip demo">示例</span>':`<span class="chip ${esc(m.status)}">${STATUS[m.status]||''}</span>`}</b>
   <small>${m.stall?m.stall+' 号摊位':'还没分摊位'}${m.wanted_stall&&!m.stall?' · 想要 '+m.wanted_stall+' 号':''} · ${esc(m.owner_email||'没有店主')}${m.whatsapp?' · '+esc(fmtWa(m.whatsapp)):''}</small></div>
   <button class="btn small" data-a="manage" data-id="${esc(m.id)}">管理</button></div>`).join(''):'<p class="empty">还没有商家</p>'}</div>
   <div class="card"><b>摊位数量</b><p class="note">现在有 ${stalls.length} 个摊位，其中 ${stalls.filter(s=>!s.merchant_id).length} 个开放进驻。</p><div class="two"><input id="stallN" type="number" min="1" max="40" value="${stalls.length}"><button class="btn" data-a="stallN">改摊位数</button></div><p class="note">只能加，不会删掉已有的摊位。</p></div>
   <h2>节庆市集</h2>${fest.err?`<div class="card"><p class="note">${esc(fest.err)}</p></div>`:`<div class="card"><p class="note" style="margin-top:0">小街最东边的节庆广场：舞台看板的字、两个精选摊位都在这里改。改好按保存，小街马上更新。</p>
   <label for="fOn">节庆广场</label><select id="fOn"><option value="1" ${fest.is_on?'selected':''}>打开</option><option value="0" ${fest.is_on?'':'selected'}>关掉</option></select>
   <label for="fTitle">看板大字（最多 20 字）</label><input id="fTitle" maxlength="20" value="${esc(fest.title||'')}">
   <label for="fSub">看板小字（最多 40 字）</label><input id="fSub" maxlength="40" value="${esc(fest.sub||'')}" placeholder="例如：本周末草莓节，全场摊位有优惠">
   <label>精选摊位（不选就自动挑前面两个有商家的摊位）</label><div class="two">${[0,1].map(j=>`<select id="fF${j}"><option value="">自动</option>${stalls.filter(x=>x.merchant_id).map(x=>{const mm=all.find(y=>y.id===x.merchant_id);return `<option value="${x.no}" ${(fest.featured||[])[j]===x.no?'selected':''}>${x.no} 号 · ${esc(mm?mm.name:'')}</option>`}).join('')}</select>`).join('')}</div>
   <button class="btn full" data-a="festSave">保存节庆设定</button><p class="msg" id="fMsg"></p></div>`} <h2>小街时间</h2>${fest.err?`<div class="card"><p class="note">${esc(fest.err)}</p></div>`:fest.day_minutes==null?`<div class="card"><p class="note">要先在 Supabase 跑 step9.sql，才能改小街的时间。现在小街是 16 分钟一天。</p></div>`:`<div class="card"><p class="note" style="margin-top:0">小街有白天和晚上，所有人看到的时间一样。晚上摊位和串灯会亮，菜园没有人干活。</p> <label for="dMin">一天多长（真实的分钟，白天加晚上）</label><input id="dMin" type="number" min="4" max="120" inputmode="numeric" value="${+fest.day_minutes||16}"> <label for="dMode">时间</label><select id="dMode"><option value="auto" ${fest.time_mode==='auto'||!fest.time_mode?'selected':''}>自动（白天晚上轮流）</option><option value="day" ${fest.time_mode==='day'?'selected':''}>一直白天</option><option value="night" ${fest.time_mode==='night'?'selected':''}>一直晚上</option></select> <button class="btn full" data-a="timeSave">保存时间设定</button><p class="msg" id="tMsg"></p></div>`} <h2>小街人物</h2>${fest.err?'':fest.player_char==null?`<div class="card"><p class="note">要先在 Supabase 跑 step10.sql，才能选人物。现在大家看到的是女孩和小狗。</p></div>`:`<div class="card"><p class="note" style="margin-top:0">没登入的顾客在小街走路用的人物。登入的顾客用自己选的人物。改了以后，重新打开小街就会换。</p><label for="pChar">人物</label><select id="pChar"><option value="girl" ${fest.player_char!=='alex'?'selected':''}>女孩和小狗</option><option value="alex" ${fest.player_char==='alex'?'selected':''}>眼镜男生</option></select> <button class="btn full" data-a="charSave">保存人物</button><p class="msg" id="cMsg"></p></div>`}
   <h2>管理员</h2><div class="card">${adm.error?`<p class="note">要先在 Supabase 跑 step3.sql，这里才能用。</p>`:(adm.data||[]).map(x=>`<div class="row"><div class="tx"><b>${esc(x.email)}</b>${x.email===me.email?'<small>你自己</small>':''}</div>${(adm.data||[]).length>1?`<button class="btn small red" data-a="rmAdmin" data-email="${esc(x.email)}">移除</button>`:''}</div>`).join('')}
   ${adm.error?'':`<label for="newAdmin">新增管理员（对方要先在商家后台注册）</label><div class="two"><input id="newAdmin" type="email" placeholder="对方注册用的邮箱"><button class="btn" data-a="addAdmin">新增</button></div><p class="msg" id="admMsg"></p>`}</div>`;return}
 const {data}=await sb.from('merchants').select('*').eq('owner',me.id).order('created_at');
 mine=data||[];const oerr=await loadOrders(mine.map(m=>m.id));if(!oerr)checkNew();
 if(!stack.length){const rm=mine.find(m=>m.status==='removed'&&!seenRemoved(m));if(rm)setTimeout(()=>removedNotice(rm),50)}
 const tabs=`<div class="tabs" style="margin-top:12px"><button data-v="shops" class="${view==='shops'?'on':''}">我的摊位</button><button data-v="orders" class="${view==='orders'?'on':''}">订单${newCount?' ('+newCount+' 新)':''}</button></div>`;
 if(view==='orders'){const groups=[['new','新订单'],['accepted','已接单'],['packing','打包中'],['shipped','已寄出'],['delivered','已送达'],['done','已完成'],['cancelled','已取消']];
  app.innerHTML=`<p class="note" style="margin:4px 2px 0">登录账号：${esc(me.email)}</p>${tabs}${oerr?`<div class="card"><p class="note">订单功能还没开好：管理员要先在 Supabase 跑 step4.sql。</p></div>`:orders.length?groups.map(([k,t])=>{const os=orders.filter(o=>o.status===k);return os.length?`<h2>${t}（${os.length}）</h2>`+os.map(o=>orderCard(o,true)).join(''):''}).join(''):'<div class="card"><p class="empty">还没有订单。顾客在小街你的摊位下单，就会出现在这里。</p></div>'}`;return}
 app.innerHTML=`<p class="note" style="margin:4px 2px 0">登录账号：${esc(me.email)}</p>${tabs}<h2>我的摊位</h2>${mine.length?mine.map(m=>{const st=stalls.find(s=>s.merchant_id===m.id);return `<div class="card"><div class="shop"><div class="sign" style="${signCss(m)}"><b>${esc(m.name)}</b><small>${esc(m.tag)}</small></div></div>
  ${m.status==='removed'?`<p class="msg"><span class="chip removed">已移除</span> 这间店已经被金马伦小街移除${m.removed_at?'（'+esc(new Date(m.removed_at).toLocaleDateString('zh-CN'))+'）':''}，不能再上架和修改。订单还看得到。</p><button class="btn full ghost" data-a="rmNote" data-id="${esc(m.id)}">看移除通知</button></div>`:`<p class="msg"><span class="chip ${esc(m.status)}">${STATUS[m.status]||''}</span> ${st?st.no+' 号摊位，在小街上看得到':m.status==='pending'?'等管理员审核和分摊位'+(m.wanted_stall?'（你想要 '+m.wanted_stall+' 号）':''):m.status==='approved'?'已通过，等分摊位':'请联系管理员'}</p>
  <button class="btn full" data-a="edit" data-id="${esc(m.id)}">布置摊位</button></div>`}`}).join(''):`<div class="card"><p>你还没有摊位。先申请一个，填好招牌和产品，管理员通过后就会出现在小街上。</p></div>`}
  <button class="btn full" data-a="new">＋ 申请新摊位</button>
  <p class="note" style="margin-top:14px">开放进驻的摊位（不收租金，卖出才抽佣金）：${stalls.filter(s=>!s.merchant_id).map(s=>s.no+' 号').join('、')||'暂时没有'}</p>`}
app.addEventListener('click',async e=>{const b=e.target.closest('button');if(!b)return;
 if(b.dataset.v){view=b.dataset.v;render();return}
 const a=b.dataset.a;
 if(a==='ost'){const st=b.dataset.s;if(st==='cancelled'&&!confirm('确定取消这张订单？现货的库存会加回去。'))return;const lbl=b.textContent;b.disabled=true;b.textContent='处理中…';
  const r=await advance(b.dataset.id,st,{});if(!r.ok){b.disabled=false;b.textContent=lbl;toast(r.msg,true);return}
  toast((OST[st]||'已更新')+' #'+r.no+(st==='accepted'?'，已经移到「已接单」':''));seenNew=null;await render();return}
 if(a==='ostep'){openStep(b.dataset.id,b.dataset.s);return}
 if(a==='new')openNew();
 if(a==='edit'){const mm=mine.find(x=>x.id===b.dataset.id);if(mm&&mm.status==='removed'){removedNotice(mm);return}openEditor(b.dataset.id)}
 if(a==='rmNote'){const mm=mine.find(x=>x.id===b.dataset.id);if(mm)removedNotice(mm);return}
 if(a==='manage')openManage(b.dataset.id);
 if(a==='charSave'){const msg=$('cMsg');const r=await sb.rpc('admin_set_player',{p_char:$('pChar').value});if(r.error){msg.className='msg err';msg.textContent=/admin_set_player|function|schema/i.test(r.error.message)?'要先在 Supabase 跑 step10.sql 才能用。':r.error.message;return}msg.className='msg ok';msg.textContent='保存好了，顾客重新打开小街就会看到这个人物。';toast('小街人物保存好了');return}
 if(a==='timeSave'){const msg=$('tMsg');const r=await sb.rpc('admin_set_daytime',{d_min:parseInt($('dMin').value,10)||16,d_mode:$('dMode').value});if(r.error){msg.className='msg err';msg.textContent=/admin_set_daytime|function|schema/i.test(r.error.message)?'要先在 Supabase 跑 step9.sql 才能用。':r.error.message;return}msg.className='msg ok';msg.textContent='保存好了，小街的时间已经更新。';toast('小街时间保存好了');return}
 if(a==='festSave'){const msg=$('fMsg');const fe=[$('fF0').value,$('fF1').value].filter(Boolean).map(Number);
  const r=await sb.rpc('admin_set_festival',{f_on:$('fOn').value==='1',f_title:$('fTitle').value,f_sub:$('fSub').value,f_featured:[...new Set(fe)]});
  if(r.error){msg.className='msg err';msg.textContent=r.error.message;return}msg.className='msg ok';msg.textContent='保存好了，小街上的节庆广场已经更新。';toast('节庆设定保存好了');return}
 if(a==='addAdmin'||a==='rmAdmin'){const em=a==='addAdmin'?$('newAdmin').value.trim():b.dataset.email;if(!em)return;if(a==='rmAdmin'&&!confirm('确定把 '+em+' 移出管理员？'))return;
  const r=await sb.rpc(a==='addAdmin'?'admin_add_admin':'admin_remove_admin',a==='addAdmin'?{new_email:em}:{old_email:em});
  if(r.error){const m=$('admMsg');if(m){m.className='msg err';m.textContent=r.error.message}else alert(r.error.message);return}
  if(a==='rmAdmin'&&em===me.email){admin=false}await render();return}
 if(a==='stallN'){const n=+$('stallN').value;const {error}=await sb.rpc('admin_add_stalls',{total:n});if(error)alert(error.message);render()}});

/* ---------- 申请新摊位 ---------- */
function freeOpts(sel){return `<option value="">先不选</option>`+stalls.filter(s=>!s.merchant_id).map(s=>`<option value="${s.no}" ${+sel===s.no?'selected':''}>${s.no} 号摊位</option>`).join('')}
function openNew(){open(head('申请新摊位')+`<div class="sbd"><form id="newF" class="card">
 <label for="nName">店名（最多 20 字）</label><input id="nName" maxlength="20" required placeholder="例如：阿明的草莓园">
 <label for="nTag">一句话介绍你卖什么</label><input id="nTag" maxlength="40" placeholder="例如：新鲜草莓 · 果酱 · 草莓干">
 <label for="nWa">WhatsApp 号码（客人下单会发到这里）</label><input id="nWa" inputmode="tel" placeholder="例如 0123456789">
 <label for="nStall">想要哪个摊位</label><select id="nStall">${freeOpts()}</select>
 <button class="btn full">提交申请</button><p class="msg" id="nMsg"></p></form></div>`)}

/* ---------- 布置摊位 ---------- */
let ed=null,edTab='sign';
async function openEditor(id){const {data:m,error}=await sb.from('merchants').select('*').eq('id',id).single();if(error){alert(error.message);return}
 const [{data:pr},{data:fq}]=await Promise.all([sb.from('products').select('*').eq('merchant_id',id).order('sort').order('created_at'),sb.from('faqs').select('*').eq('merchant_id',id).order('sort')]);
 ed={m,pr:pr||[],fq:fq||[],dy:[]};if(m.decor==='grocery'){const {data:dy}=await sb.from('farm_diary').select('*').eq('merchant_id',id).order('created_at');ed.dy=dy||[]}edTab='sign';stack=[];open(editorHtml());onBack=null}
function editorHtml(){const m=ed.m,c=isHex(m.color)?m.color:'#2f7a4f';const assigned=stalls.find(s=>s.merchant_id===m.id);
 const tabs=`<div class="tabs"><button data-et="sign" class="${edTab==='sign'?'on':''}">招牌</button><button data-et="prod" class="${edTab==='prod'?'on':''}">产品 ${ed.pr.length}</button><button data-et="faq" class="${edTab==='faq'?'on':''}">问答 ${ed.fq.length}</button>${m.decor==='grocery'?`<button data-et="diary" class="${edTab==='diary'?'on':''}">菜园日记</button>`:''}<button data-et="reward" class="${edTab==='reward'?'on':''}">奖励</button></div>`;
 let body='';
 if(edTab==='sign')body=`<div class="prev" id="prev"><div class="tent" style="background:${c}"></div><div class="sign" style="${signCss(m)}"><b id="pvName">${esc(m.name)}</b><small id="pvTag">${esc(m.tag)}</small></div><div class="counter" style="background:${c};opacity:.85"></div></div>
  <form id="signF" class="card" style="margin-top:12px">
  <label for="eName">店名</label><input id="eName" maxlength="20" required value="${esc(m.name)}">
  <label for="eTag">一句话介绍</label><input id="eTag" maxlength="40" value="${esc(m.tag)}">
  <label>招牌颜色</label><div class="sw">${COLORS.map(x=>`<button type="button" data-col="${x}" class="${x.toLowerCase()===c.toLowerCase()?'on':''}" style="background:${x}" aria-label="颜色 ${x}"></button>`).join('')}<input type="color" id="eCol" value="${c}" style="width:52px;height:40px;padding:2px" aria-label="自己挑颜色"></div>
  <label>招牌样式</label><div class="opts" style="grid-template-columns:1fr 1fr"><button type="button" data-ss="light" class="${m.sign_style!=='dark'?'on':''}">浅底彩字</button><button type="button" data-ss="dark" class="${m.sign_style==='dark'?'on':''}">彩底白字</button></div>
  <label>摊位上摆什么</label><div class="opts">${DECOR.map(([k,t])=>`<button type="button" data-dc="${k}" class="${m.decor===k?'on':''}">${t}</button>`).join('')}</div>
  <label for="eSpecial">今日特价（会显示在小街你的摊位上，空着就不显示）</label><input id="eSpecial" maxlength="40" value="${esc(m.special||'')}" placeholder="例如：草莓一盒 RM10，只限今天">
  <label for="eGreet">客人进来时你说的话</label><textarea id="eGreet" rows="2" maxlength="80" placeholder="例如：欢迎！今天的草莓很甜，要试试吗？">${esc(m.greet)}</textarea>
  <label for="eWa">WhatsApp 号码</label><input id="eWa" inputmode="tel" value="${esc(m.whatsapp?'0'+m.whatsapp.replace(/^60/,''):'')}" placeholder="例如 0123456789">
  ${assigned?`<p class="note">你在 ${assigned.no} 号摊位。</p>`:`<label for="eStall">想要哪个摊位</label><select id="eStall">${freeOpts(m.wanted_stall)}</select>`}
  <button class="btn full">保存招牌</button><p class="msg" id="sMsg"></p></form>`;
 if(edTab==='prod')body=`<div class="card">${ed.pr.length?ed.pr.map(p=>`<div class="row"><div class="th" style="${p.photo_url?`background-image:url('${esc(p.photo_url)}')`:''}"></div><div class="tx"><b>${esc(p.name)}</b><small>${p.draft?'<span class="chip demo">草稿</span> ':p.active===false?'<span class="chip rejected">已下架</span> ':p.kind!=='preorder'&&p.stock===0?'<span class="chip pending">卖完了</span> ':''}${p.kind==='preorder'?'<span class="chip approved">预购</span> ':''}${p.photo_url&&!p.shot_at?'<span class="chip rejected">非实拍</span> ':''}${p.price==null?'价格面谈':'RM'+(+p.price)}${p.kind!=='preorder'&&p.stock!=null?' · 剩 '+p.stock+' 个':''}${p.kind==='preorder'&&p.lead_days?' · 约 '+p.lead_days+' 天':''}</small></div>${p.draft?`<button class="btn small" data-a="ppub" data-id="${esc(p.id)}">发布</button>`:`<button class="btn small ghost" data-a="ptog" data-id="${esc(p.id)}">${p.active===false?'上架':'下架'}</button>`}<button class="btn small ghost" data-a="pedit" data-id="${esc(p.id)}">改</button></div>`).join(''):'<p class="empty">还没有产品</p>'}</div>
  <div class="two"><button class="btn" data-a="padd">＋ 加一个产品</button><button class="btn ghost" data-a="pbatch">批量上架（最多 10 张）</button></div><p class="note">最多 50 个产品。价钱空着，客人会看到「价格面谈」。照片上传时会读出拍摄时间，读得到的盖「小街实拍」印章，读不到的标「非实拍」。截图和 WhatsApp 转来的照片通常读不到。</p>`;
 if(edTab==='reward'){const rw=ed.rw;if(!rw)body='<div class="card"><p class="note">正在读取奖励…</p></div>';else if(rw.err)body=`<div class="card"><p class="note">${esc(rw.err)}</p></div>`;else{const on=new Set(m.decos||[]),un=new Set(rw.unlocked||[]);
  const nxt=REWARDS.find(r=>!un.has(r[0]));
  body=`<div class="card"><b>完成 ${rw.count} 张订单</b><p class="note" style="margin:4px 0 0">顾客按「我收到了」或订单自动完成，都算一张。${nxt?'再完成 '+(nxt[2]-rw.count)+' 张，就能解锁「'+esc(nxt[1])+'」。':'所有装饰都解锁了！'}</p></div>
  <div class="card">${REWARDS.map(([k,n,need,d])=>{const u=un.has(k),o=on.has(k);return `<div class="row"><div class="rwic ${u?'':'lock'}">${u?(o?'✓':'★'):'🔒'}</div><div class="tx"><b>${esc(n)}</b><small>${esc(d)} · ${u?'已解锁':'完成 '+need+' 张订单解锁'}</small></div>${u?`<button class="btn small ${o?'ghost':''}" data-a="deco" data-k="${k}">${o?'拿下来':'挂上去'}</button>`:''}</div>`}).join('')}</div>
  <p class="note">挂上去以后，小街上你的摊位马上会出现这个装饰。</p>`}}
 if(edTab==='diary')body=`<div class="card">${(ed.dy||[]).length?ed.dy.map(d=>`<div class="row"><div class="th" style="background-image:url('${esc(d.photo_url)}')"></div><div class="tx"><b>${esc(d.crop)} · ${esc(new Date(d.shot_at||d.created_at).toLocaleDateString('zh-CN'))}</b><small>${d.shot_at?'':'<span class="chip rejected">非实拍</span> '}${esc(d.note)}</small></div><button class="btn small red" data-a="ddel" data-id="${esc(d.id)}">删除</button></div>`).join(''):'<p class="empty">还没有日记</p>'}</div>
  <form id="diaryF" class="card"><b>加一条菜园日记</b><label for="dCrop">哪一种菜（顾客在菜园点那块地会看到）</label><select id="dCrop"><option>高丽菜</option><option>生菜</option><option>番茄</option></select>
  <label for="dFile">照片（最好用手机直接拍）</label><input id="dFile" type="file" accept="image/*" required>
  <label for="dNote">一句话（最多 80 字）</label><input id="dNote" maxlength="80" placeholder="例如：种下第 14 天，叶子开始包起来了">
  <button class="btn full">上传日记</button><p class="msg" id="dMsg"></p></form><p class="note">小街后面的菜园分三块：高丽菜、生菜、番茄。顾客走进菜园，点哪一块就看到那种菜的生长照片，按日期排好。</p>`;
 if(edTab==='faq')body=`<div class="card">${ed.fq.length?ed.fq.map(f=>`<div class="row"><div class="tx"><b>${esc(f.q)}</b><small>${esc(f.a)}</small></div><button class="btn small ghost" data-a="fedit" data-id="${esc(f.id)}">改</button></div>`).join(''):'<p class="empty">还没有问答</p>'}</div>
  <button class="btn full" data-a="fadd">＋ 加问答</button><p class="note">客人在店里点「问店家」会看到这些问题，点一下就有你的回答。最多 10 个。</p>`;
 return head('布置：'+m.name)+`<div class="sbd">${tabs}${body}<button class="btn full red" data-a="mrm">移除这间店（停止营业）</button></div>`}
async function loadRw(){const id=ed.m.id;let r;try{r=await sb.rpc('my_rewards',{mid:id})}catch(e){r={error:e}}if(!ed||ed.m.id!==id)return;
 ed.rw=r.error?{err:/my_rewards|function|schema/i.test(r.error.message||'')?'奖励要先在 Supabase 跑 step8.sql 才能用。':'读不到奖励：'+r.error.message}:r.data;if(edTab==='reward')reEd()}
function reEd(){const st=sheet.querySelector('.sbd')?.scrollTop||0;stack[stack.length-1]=editorHtml();sheet.innerHTML=stack[stack.length-1];const sb2=sheet.querySelector('.sbd');if(sb2)sb2.scrollTop=st}
onBack=null;

/* ---------- 产品 ---------- */
let pPhoto=null,pId=null;
let pKind='stock';
function prodHtml(p){pKind=p&&p.kind==='preorder'?'preorder':'stock';return head(p?'改产品':'加产品')+`<div class="sbd"><form id="prodF" class="card">
 <div class="photo"><div class="th" id="pTh" style="${p&&p.photo_url?`background-image:url('${esc(p.photo_url)}')`:''}">${p&&p.photo_url?'':'没有照片'}</div><div><label for="pFile" style="margin-top:0">产品照片</label><input id="pFile" type="file" accept="image/*"></div></div>
 <label for="pName">名字（最多 30 字）</label><input id="pName" maxlength="30" required value="${esc(p?.name||'')}">
 <label for="pDesc">简单介绍</label><input id="pDesc" maxlength="80" value="${esc(p?.descr||'')}">
 <label for="pPrice">价钱 RM（空着就是价格面谈）</label><input id="pPrice" type="number" inputmode="decimal" min="0" step="0.01" value="${p&&p.price!=null?+p.price:''}">
 <label>怎么卖</label><div class="opts" style="grid-template-columns:1fr 1fr"><button type="button" data-kind="stock" class="${!p||p.kind!=='preorder'?'on':''}">现货</button><button type="button" data-kind="preorder" class="${p&&p.kind==='preorder'?'on':''}">预购 / 接单才做</button></div>
 <div id="stockBox" ${p&&p.kind==='preorder'?'hidden':''}><label for="pStock">库存（空着就是不限；卖到 0 会自动从小街消失）</label><input id="pStock" type="number" inputmode="numeric" min="0" step="1" value="${p&&p.stock!=null?p.stock:''}"></div>
 <div id="leadBox" ${p&&p.kind==='preorder'?'':'hidden'}><label for="pLead">下单后大约几天做好</label><input id="pLead" type="number" inputmode="numeric" min="1" max="90" step="1" value="${p&&p.lead_days?p.lead_days:''}" placeholder="例如 7"></div>
 <label style="display:flex;gap:10px;align-items:center"><input id="pActive" type="checkbox" style="width:22px;height:22px" ${!p||p.active!==false?'checked':''}> 上架（顾客看得到）</label>
 <button class="btn full">保存</button><p class="msg" id="pMsg"></p>${p?'<button type="button" class="btn full red" data-a="pdel">删除这个产品</button>':''}</form></div>`}
function faqHtml(f){return head(f?'改问答':'加问答')+`<div class="sbd"><form id="faqF" class="card">
 <label for="fQ">客人可能问的问题（最多 40 字）</label><input id="fQ" maxlength="40" required value="${esc(f?.q||'')}" placeholder="例如：可以送货吗？">
 <label for="fA">你的回答（最多 200 字）</label><textarea id="fA" rows="4" maxlength="200" required placeholder="例如：Brinchang 附近可以，下单时写地址。">${esc(f?.a||'')}</textarea>
 <button class="btn full">保存</button><p class="msg" id="fMsg"></p>${f?'<button type="button" class="btn full red" data-a="fdel">删除这个问答</button>':''}</form></div>`}

async function shrink(file){const img=await new Promise((ok,no)=>{const i=new Image();i.onload=()=>ok(i);i.onerror=no;i.src=URL.createObjectURL(file)});
 const k=Math.min(1,1000/Math.max(img.width,img.height)),w=Math.round(img.width*k),h=Math.round(img.height*k);
 const cv=document.createElement('canvas');cv.width=w;cv.height=h;cv.getContext('2d').drawImage(img,0,0,w,h);URL.revokeObjectURL(img.src);
 return await new Promise(ok=>cv.toBlob(ok,'image/jpeg',.82))}

/* ---------- 批量上架 ---------- */
let batch=[];
function batchHtml(){return head('批量上架')+`<div class="sbd" id="bBody">${batchBody()}</div>`}
function batchBody(){if(!batch.length)return `<div class="card"><label for="bFiles" style="margin-top:0">一次挑最多 10 张照片，每张照片变成一个产品</label><input id="bFiles" type="file" accept="image/*" multiple><p class="note">手机可以从相册挑，电脑可以从文件夹挑。</p></div>`;
 return `<div class="card"><label for="bAll" style="margin-top:0">全部用同一个价钱 RM</label><div class="two"><input id="bAll" type="number" inputmode="decimal" min="0" step="0.01"><button type="button" class="btn ghost" data-a="ball">全部套用</button></div></div>
 ${batch.map((x,i)=>`<div class="card"><div class="photo"><div class="th" style="background-image:url('${x.url}')"></div><div><b>第 ${i+1} 张</b><p class="note" style="margin:4px 0">${x.shot?'拍摄时间：'+esc(new Date(x.shot).toLocaleString('zh-CN',{hour12:false})):'读不到拍摄时间，会标「非实拍」'}</p>${i?`<button type="button" class="btn small ghost" data-a="bcopy" data-i="${i}">复制上一张</button>`:''} <button type="button" class="btn small red" data-a="bdel" data-i="${i}">拿掉</button></div></div>
  <label for="bn${i}">名字</label><input id="bn${i}" maxlength="30" value="${esc(x.name)}">
  <div class="two"><div><label for="bp${i}">价钱 RM</label><input id="bp${i}" type="number" inputmode="decimal" min="0" step="0.01" value="${esc(x.price)}" placeholder="空着=面谈"></div>
  <div>${x.kind==='preorder'?`<label for="bl${i}">约几天做好</label><input id="bl${i}" type="number" inputmode="numeric" min="1" max="90" value="${esc(x.lead)}">`:`<label for="bs${i}">库存</label><input id="bs${i}" type="number" inputmode="numeric" min="0" value="${esc(x.stock)}" placeholder="空着=不限">`}</div></div>
  <div class="opts" style="grid-template-columns:1fr 1fr;margin-top:8px"><button type="button" data-a="bkind" data-k="stock" data-i="${i}" class="${x.kind!=='preorder'?'on':''}">现货</button><button type="button" data-a="bkind" data-k="preorder" data-i="${i}" class="${x.kind==='preorder'?'on':''}">预购 / 接单才做</button></div>
  <label for="bd${i}">简单介绍</label><input id="bd${i}" maxlength="80" value="${esc(x.descr)}"></div>`).join('')}
 <div class="two"><button type="button" class="btn ghost" data-a="bdraft">存草稿</button><button type="button" class="btn" data-a="bsave">全部上架</button></div><p class="msg" id="bMsg"></p>`}
function readBatch(){batch.forEach((x,i)=>{const g=k=>{const e=$(k+i);return e?e.value:null};x.name=g('bn')??x.name;x.price=g('bp')??x.price;x.descr=g('bd')??x.descr;if(x.kind==='preorder')x.lead=g('bl')??x.lead;else x.stock=g('bs')??x.stock})}
function reBatch(){const st=$('bBody')?.scrollTop||0;stack[stack.length-1]=batchHtml();sheet.innerHTML=stack[stack.length-1];$('bBody').scrollTop=st}
async function saveBatch(draft,b){readBatch();const msg=$('bMsg');msg.className='msg';
 const bad=batch.findIndex(x=>!String(x.name).trim());if(bad>=0){msg.className='msg err';msg.textContent='第 '+(bad+1)+' 张还没有名字';return}
 b.disabled=true;let ok=0;for(let i=0;i<batch.length;i++){const x=batch[i];if(x.done){ok++;continue}msg.textContent='上传中 '+(i+1)+'/'+batch.length+'…';
  try{const blob=await JalanPhoto.shrink(x.file);const path=me.id+'/'+Date.now()+'-'+i+'.jpg';const up=await sb.storage.from('product-photos').upload(path,blob,{contentType:'image/jpeg',upsert:false});if(up.error)throw up.error;
   const pv=String(x.price||'').trim(),sv=String(x.stock||'').trim(),lv=String(x.lead||'').trim();
   const row={merchant_id:ed.m.id,name:String(x.name).trim().slice(0,30),descr:String(x.descr||'').trim().slice(0,80),price:pv===''?null:Math.round(+pv*100)/100,kind:x.kind==='preorder'?'preorder':'stock',stock:x.kind==='preorder'||sv===''?null:Math.max(0,Math.floor(+sv)),lead_days:x.kind==='preorder'&&lv?Math.min(90,Math.max(1,Math.floor(+lv))):null,
    photo_url:sb.storage.from('product-photos').getPublicUrl(path).data.publicUrl,shot_at:x.shot,draft,active:true,sort:Math.floor(Date.now()/1000)+i};
   const r=await sb.from('products').insert(row).select().single();if(r.error)throw r.error;ed.pr.push(r.data);x.done=true;ok++}catch(err){msg.className='msg err';msg.textContent='第 '+(i+1)+' 张没成功：'+(err.message||err)+'。已经好的 '+ok+' 张不用重来，改好再按一次。';b.disabled=false;return}}
 batch.forEach(x=>URL.revokeObjectURL(x.url));batch=[];close()}

/* ---------- 管理 ---------- */
let mg=null;
function manageHtml(){const m=mg;const opts=stalls.map(s=>{const who=s.merchant_id&&s.merchant_id!==m.id?(all.find(x=>x.id===s.merchant_id)?.name||'有人'):'';return `<option value="${s.no}" ${m.stall===s.no?'selected':''}>${s.no} 号${who?'（现在是 '+esc(who)+'）':s.merchant_id===m.id?'（现在）':'（空）'}</option>`}).join('');
 return head('管理：'+m.name)+`<div class="sbd"><div class="card"><p><span class="chip ${esc(m.status)}">${STATUS[m.status]}</span> ${m.stall?m.stall+' 号摊位':'还没分摊位'}${m.wanted_stall?' · 想要 '+m.wanted_stall+' 号':''}</p><p class="note">店主：${esc(m.owner_email||'没有')}${m.whatsapp?' · WhatsApp '+esc(fmtWa(m.whatsapp)):''}</p>${m.status==='removed'?`<p class="msg err">${m.removed_at?esc(new Date(m.removed_at).toLocaleDateString('zh-CN'))+' ':''}移除。原因：${esc(m.removed_reason||'没有写')}。要恢复营业，在下面重新分配摊位就可以。</p>`:''}
 <label for="mgStall">分配摊位（分了就自动通过、上架）</label><select id="mgStall"><option value="">不分配</option>${opts}</select>
 <button class="btn full" data-a="assign">确定摊位</button>
 <div class="two" style="margin-top:10px"><button class="btn ghost" data-a="reject">不通过</button><button class="btn ghost" data-a="mgEdit">布置这个摊位</button></div>
 <label for="mgOwner">把这个摊位转给别的账号</label><div class="two"><input id="mgOwner" type="email" placeholder="对方注册用的邮箱"><button class="btn" data-a="owner">转过去</button></div><p class="note">对方要先在商家后台注册。转过去以后，对方登录商家后台就能布置这个摊位。</p>
 <label for="mgBonus">送奖励单数（测试或奖励商家用，会加在完成订单数上）</label><div class="two"><input id="mgBonus" type="number" min="0" max="1000" inputmode="numeric" placeholder="${mg.rwc!=null?'现在算 '+mg.rwc+' 张':'例如 10'}"><button class="btn" data-a="bonus">设定</button></div>
 <p class="msg" id="mgMsg"></p></div>${m.status!=='removed'?`<button class="btn full red" data-a="mrm2">移除这间店（停止营业）</button>`:''}</div>`}
/* ---------- 移除商店（停止营业）---------- */
let rmId=null;
function openRemove(id,name){rmId=id;open(head('移除「'+name+'」')+`<div class="sbd"><div class="card"><p style="margin-top:0">移除以后：</p><ul class="note" style="margin:0 0 8px 18px;padding:0"><li>这间店马上从小街上消失，摊位空出来</li><li>店主不能再上架、修改产品和招牌</li><li>店主还看得到订单，还没做完的订单要继续处理或退款</li><li>店主下次打开商家后台会看到移除通知和原因</li><li>订单记录会留着。以后要恢复，重新分配摊位就可以</li></ul>
 <label for="rmWhy">原因（店主会看到，最多 200 字，可以不写）</label><textarea id="rmWhy" maxlength="200" rows="3" placeholder="例如：多次没有出货，平台决定停止合作"></textarea>
 <button class="btn full red" data-a="rmGo">确定移除</button><p class="msg" id="rmMsg"></p></div></div>`)}
function openManage(id){mg=all.find(x=>x.id===id);if(!mg)return;stack=[];open(manageHtml());sb.rpc('my_rewards',{mid:id}).then(r=>{if(!r.error&&r.data&&mg&&mg.id===id){mg.rwc=r.data.count;const i=$('mgBonus');if(i)i.placeholder='现在算 '+r.data.count+' 张'}},()=>{})}

/* ---------- 弹窗里的按钮和表单 ---------- */
sheet.addEventListener('click',async e=>{const b=e.target.closest('button');if(!b)return;
 if(b.dataset.a==='close'){close();return}
 if(b.dataset.et){edTab=b.dataset.et;reEd();if(edTab==='reward')loadRw();return}
 if(b.dataset.col){ed.m.color=b.dataset.col;livePrev();sheet.querySelectorAll('[data-col]').forEach(x=>x.classList.toggle('on',x===b));$('eCol').value=b.dataset.col;return}
 if(b.dataset.ss){ed.m.sign_style=b.dataset.ss;sheet.querySelectorAll('[data-ss]').forEach(x=>x.classList.toggle('on',x===b));livePrev();return}
 if(b.dataset.kind){pKind=b.dataset.kind;sheet.querySelectorAll('[data-kind]').forEach(x=>x.classList.toggle('on',x===b));$('stockBox').hidden=pKind==='preorder';$('leadBox').hidden=pKind!=='preorder';return}
 if(b.dataset.dc){ed.m.decor=b.dataset.dc;sheet.querySelectorAll('[data-dc]').forEach(x=>x.classList.toggle('on',x===b));return}
 const a=b.dataset.a;
 if(a==='deco'){const k=b.dataset.k,cur=new Set(ed.m.decos||[]);cur.has(k)?cur.delete(k):cur.add(k);b.disabled=true;
  const {data,error}=await sb.from('merchants').update({decos:[...cur]}).eq('id',ed.m.id).select().single();
  if(error){b.disabled=false;toast(/decos|column/i.test(error.message)?'奖励要先在 Supabase 跑 step8.sql 才能用。':'没有成功：'+error.message,true);return}
  ed.m=data;reEd();toast(cur.has(k)?'挂上去了，小街上马上看得到':'拿下来了');return}
 if(a==='padd'){pId=null;pPhoto=null;open(prodHtml(null));onBack=reEd;return}
 if(a==='ppub'){const {data,error}=await sb.from('products').update({draft:false,active:true}).eq('id',b.dataset.id).select().single();if(error){alert(error.message);return}ed.pr=ed.pr.map(x=>x.id===data.id?data:x);reEd();return}
 if(a==='ddel'){if(!confirm('确定删除这条日记？'))return;const {error}=await sb.from('farm_diary').delete().eq('id',b.dataset.id);if(error){alert(error.message);return}ed.dy=ed.dy.filter(x=>x.id!==b.dataset.id);reEd();return}
 if(a==='pbatch'){batch=[];open(batchHtml());onBack=reEd;return}
 if(a==='bcopy'){readBatch();const i=+b.dataset.i;if(i>0){const pr=batch[i-1];Object.assign(batch[i],{name:pr.name,price:pr.price,stock:pr.stock,kind:pr.kind,lead:pr.lead,descr:pr.descr})}reBatch();return}
 if(a==='bkind'){readBatch();batch[+b.dataset.i].kind=b.dataset.k;reBatch();return}
 if(a==='bdel'){readBatch();URL.revokeObjectURL(batch[+b.dataset.i].url);batch.splice(+b.dataset.i,1);reBatch();return}
 if(a==='ball'){readBatch();const v=$('bAll').value.trim();batch.forEach(x=>x.price=v);reBatch();return}
 if(a==='bsave'||a==='bdraft'){saveBatch(a==='bdraft',b);return}
 if(a==='ptog'){const p=ed.pr.find(x=>x.id===b.dataset.id);const {data,error}=await sb.from('products').update({active:p.active===false}).eq('id',p.id).select().single();if(error){alert(error.message);return}ed.pr=ed.pr.map(x=>x.id===p.id?data:x);reEd();return}
 if(a==='pedit'){pId=b.dataset.id;pPhoto=null;open(prodHtml(ed.pr.find(p=>p.id===pId)));onBack=reEd;return}
 if(a==='fadd'){fId=null;open(faqHtml(null));onBack=reEd;return}
 if(a==='fedit'){fId=b.dataset.id;open(faqHtml(ed.fq.find(f=>f.id===fId)));onBack=reEd;return}
 if(a==='pdel'){if(!confirm('确定删除这个产品？'))return;const {error}=await sb.from('products').delete().eq('id',pId);if(error){$('pMsg').textContent=error.message;return}ed.pr=ed.pr.filter(p=>p.id!==pId);close();return}
 if(a==='fdel'){if(!confirm('确定删除这个问答？'))return;const {error}=await sb.from('faqs').delete().eq('id',fId);if(error){$('fMsg').textContent=error.message;return}ed.fq=ed.fq.filter(f=>f.id!==fId);close();return}
 if(a==='mrm'){openRemove(ed.m.id,ed.m.name);return}
 if(a==='mrm2'){openRemove(mg.id,mg.name);return}
 if(a==='rmGo'){const msg=$('rmMsg');b.disabled=true;const r=await sb.rpc('admin_remove_merchant',{mid:rmId,reason:$('rmWhy').value.trim()});if(r.error){b.disabled=false;msg.className='msg err';msg.textContent=/admin_remove_merchant|function|schema/i.test(r.error.message)?'要先在 Supabase 跑 step11.sql 才能移除。':r.error.message;return}closeAll();toast('已经移除，摊位空出来了');return}
 if(a==='bonus'){const msg=$('mgMsg'),n=parseInt($('mgBonus').value,10);if(isNaN(n)||n<0){msg.className='msg err';msg.textContent='请填 0 到 1000 的数字';return}
  const r=await sb.rpc('admin_set_bonus',{mid:mg.id,n});if(r.error){msg.className='msg err';msg.textContent=/admin_set_bonus|function|schema/i.test(r.error.message)?'要先在 Supabase 跑 step8.sql 才能用。':r.error.message;return}
  const c=await sb.rpc('my_rewards',{mid:mg.id});msg.className='msg ok';msg.textContent='好了，现在算 '+(c.data?c.data.count:'?')+' 张完成订单。商家在「奖励」页就能挂上解锁的装饰。';return}
 if(a==='assign'||a==='reject'||a==='owner'){const msg=$('mgMsg');msg.className='msg';msg.textContent='请稍等…';let r;
  if(a==='assign'){const v=$('mgStall').value;r=await sb.rpc('admin_assign',{mid:mg.id,stall_no:v?+v:null})}
  if(a==='reject')r=await sb.rpc('admin_set_status',{mid:mg.id,new_status:'rejected'});
  if(a==='owner')r=await sb.rpc('admin_set_owner',{mid:mg.id,owner_email:$('mgOwner').value});
  if(r.error){msg.className='msg err';msg.textContent=r.error.message;return}
  await loadStalls();const {data}=await sb.rpc('admin_list_merchants');all=data||[];mg=all.find(x=>x.id===mg.id)||mg;stack[stack.length-1]=manageHtml();sheet.innerHTML=stack[stack.length-1];$('mgMsg').textContent=a==='owner'?'好了，摊位已经转过去。':'好了，小街上已经更新。';return}
 if(a==='mgEdit'){const id=mg.id;await openEditor(id);return}
});
let fId=null;
function livePrev(){const p=$('prev');if(!p)return;const n=$('eName'),t=$('eTag');if(n)ed.m.name=n.value;if(t)ed.m.tag=t.value;const c=isHex(ed.m.color)?ed.m.color:'#2f7a4f';
 p.querySelector('.tent').style.background=c;p.querySelector('.counter').style.background=c;const s=p.querySelector('.sign');s.setAttribute('style',signCss(ed.m));$('pvName').textContent=ed.m.name;$('pvTag').textContent=ed.m.tag}
sheet.addEventListener('input',e=>{if(e.target.id==='eName'||e.target.id==='eTag')livePrev();if(e.target.id==='eCol'){ed.m.color=e.target.value;sheet.querySelectorAll('[data-col]').forEach(x=>x.classList.remove('on'));livePrev()}});
sheet.addEventListener('change',async e=>{if(e.target.id==='bFiles'){const fs=[...e.target.files].slice(0,10);if(e.target.files.length>10)alert('一次最多 10 张，只拿前面 10 张');for(const f of fs){batch.push({file:f,url:URL.createObjectURL(f),shot:await JalanPhoto.exifDate(f),name:'',price:'',stock:'',kind:'stock',lead:'',descr:''})}reBatch();return}
 if(e.target.id==='pFile'&&e.target.files[0]){pPhoto=e.target.files[0];const th=$('pTh');th.textContent='';th.style.backgroundImage=`url('${URL.createObjectURL(pPhoto)}')`}});
sheet.addEventListener('submit',async e=>{e.preventDefault();const f=e.target;
 if(f.id==='newF'){const msg=$('nMsg');const name=$('nName').value.trim();if(!name)return;msg.className='msg';msg.textContent='请稍等…';
  const row={name,tag:$('nTag').value.trim(),whatsapp:normWa($('nWa').value),wanted_stall:$('nStall').value?+$('nStall').value:null,greet:'欢迎光临！'};
  const {data,error}=await sb.from('merchants').insert(row).select('id').single();if(error){msg.className='msg err';msg.textContent=error.message;return}
  await openEditor(data.id);return}
 if(f.id==='signF'){const msg=$('sMsg');msg.className='msg';msg.textContent='保存中…';
  const row={name:$('eName').value.trim(),tag:$('eTag').value.trim(),special:$('eSpecial').value.trim(),color:ed.m.color,sign_style:ed.m.sign_style,decor:ed.m.decor,greet:$('eGreet').value.trim(),whatsapp:normWa($('eWa').value)};
  if($('eStall'))row.wanted_stall=$('eStall').value?+$('eStall').value:null;
  const {error}=await sb.from('merchants').update(row).eq('id',ed.m.id);if(error){msg.className='msg err';msg.textContent=error.message;return}
  Object.assign(ed.m,row);msg.textContent=ed.m.status==='approved'?'保存好了，小街上的摊位已经跟着变。':'保存好了。';return}
 if(f.id==='prodF'){const msg=$('pMsg');msg.className='msg';msg.textContent='保存中…';
  const pv=$('pPrice').value.trim(),sv=$('pStock').value.trim(),lv=$('pLead').value.trim();const row={merchant_id:ed.m.id,name:$('pName').value.trim(),descr:$('pDesc').value.trim(),price:pv===''?null:Math.round(+pv*100)/100,kind:pKind,stock:pKind==='preorder'||sv===''?null:Math.max(0,Math.floor(+sv)),lead_days:pKind==='preorder'&&lv?Math.min(90,Math.max(1,Math.floor(+lv))):null,active:$('pActive').checked};
  if(pPhoto){try{row.shot_at=await JalanPhoto.exifDate(pPhoto);const blob=await JalanPhoto.shrink(pPhoto);const path=me.id+'/'+Date.now()+'.jpg';
    const up=await sb.storage.from('product-photos').upload(path,blob,{contentType:'image/jpeg',upsert:false});if(up.error)throw up.error;
    row.photo_url=sb.storage.from('product-photos').getPublicUrl(path).data.publicUrl}catch(err){msg.className='msg err';msg.textContent='照片上传失败：'+(err.message||err);return}}
  let r;if(pId)r=await sb.from('products').update(row).eq('id',pId).select().single();else{row.sort=Math.floor(Date.now()/1000);r=await sb.from('products').insert(row).select().single()}
  if(r.error){msg.className='msg err';msg.textContent=r.error.message;return}
  if(pId)ed.pr=ed.pr.map(p=>p.id===pId?r.data:p);else ed.pr.push(r.data);close();return}
 if(f.id==='diaryF'){const msg=$('dMsg'),file=$('dFile').files[0];if(!file)return;msg.className='msg';msg.textContent='上传中…';
  try{const shot=await JalanPhoto.exifDate(file);const blob=await JalanPhoto.shrink(file);const path=me.id+'/d'+Date.now()+'.jpg';const up=await sb.storage.from('product-photos').upload(path,blob,{contentType:'image/jpeg',upsert:false});if(up.error)throw up.error;
   const r=await sb.from('farm_diary').insert({merchant_id:ed.m.id,crop:$('dCrop').value,note:$('dNote').value.trim(),photo_url:sb.storage.from('product-photos').getPublicUrl(path).data.publicUrl,shot_at:shot}).select().single();if(r.error)throw r.error;
   ed.dy.push(r.data);reEd()}catch(err){msg.className='msg err';msg.textContent='没成功：'+(err.message||err)}return}
 if(f.id==='faqF'){const msg=$('fMsg');msg.className='msg';msg.textContent='保存中…';
  const row={merchant_id:ed.m.id,q:$('fQ').value.trim(),a:$('fA').value.trim()};
  let r;if(fId)r=await sb.from('faqs').update(row).eq('id',fId).select().single();else{row.sort=Math.floor(Date.now()/1000);r=await sb.from('faqs').insert(row).select().single()}
  if(r.error){msg.className='msg err';msg.textContent=r.error.message;return}
  if(fId)ed.fq=ed.fq.map(x=>x.id===fId?r.data:x);else ed.fq.push(r.data);close();return}
});

/* ---------- 订单下一步 ---------- */
async function advance(id,st,x){let r;try{r=await sb.rpc('order_advance',{oid:id,st,photo:x.photo||'',shot:x.shot||null,memo:x.memo||'',cour:x.cour||'',trk:x.trk||''})}catch(err){r={error:err}}
 if(!r.error&&r.data&&r.data.length)return {ok:true,no:r.data[0].order_no};
 const m=String(r.error?.message||'');
 if(r.error&&/order_advance|function|schema cache/i.test(m)&&['accepted','done','cancelled'].includes(st)){let u;try{u=await sb.from('orders').update({status:st}).eq('id',id).select('id,no')}catch(err){u={error:err}}
  if(!u.error&&u.data&&u.data.length)return {ok:true,no:u.data[0].no};return {ok:false,msg:u.error?'没有成功：'+(u.error.message||u.error):'没有改到这张订单。请按右上角退出，重新登录再试一次。'}}
 if(r.error&&/order_advance|function|schema cache/i.test(m))return {ok:false,msg:'打包、寄出和照片要先在 Supabase 跑 step6.sql 才能用。'};
 if(r.error&&/check constraint|orders_status_check/i.test(m))return {ok:false,msg:'「已送达」要先在 Supabase 跑 step7.sql 才能用。'};
 return {ok:false,msg:r.error?'没有成功：'+m:'没有改到这张订单，请刷新再试。'}}
let stepFile=null,stepUrl=null,scanSub=null,scanTimer=null,scanStop=null;
function courierOpts(sel){return '<option value="">选快递公司</option>'+JalanScan.COURIERS.map(c=>`<option value="${esc(c.k)}"${c.k===sel?' selected':''}>${esc(c.n)}</option>`).join('')}
function stopScanWatch(){try{scanSub&&sb.removeChannel(scanSub)}catch(_){}scanSub=null;clearInterval(scanTimer);scanTimer=null;try{scanStop&&scanStop()}catch(_){}scanStop=null}
function openStep(id,st){const o=orders.find(x=>x.id===id);if(!o)return;stopScanWatch();stepFile=null;stepUrl=null;
 const ps=PRESET[st]||[];const fine=window.matchMedia&&matchMedia('(pointer:fine)').matches;
 open(`${head('#'+o.no+' 改成「'+OST[st]+'」')}<div class="sbd"><form id="stepF" data-id="${esc(id)}" data-s="${esc(st)}">
  ${st==='shipped'?`<div class="card soft"><b>快递和单号</b>
   <label for="sCour">快递公司</label><select id="sCour">${courierOpts('')}</select>
   <label for="sTrk">追踪单号</label><input id="sTrk" maxlength="60" autocomplete="off" placeholder="可以扫条码，也可以自己打">
   <div class="acts" style="margin-top:8px"><button class="btn ghost" type="button" data-a="scanCam">用相机扫条码</button>
   <label class="btn ghost filebtn">拍 / 选面单照片，自动读单号<input type="file" accept="image/*" capture="environment" id="sLabel"></label>
   ${fine?`<button class="btn ghost" type="button" data-a="scanPhone">在电脑上？用手机扫</button>`:''}</div>
   <div id="scanBox"></div><p class="note" id="scanNote">读到的单号请核对一次再按确定。</p></div>`:''}
  <label for="sPhoto">${st==='packing'?'打包照片':st==='shipped'?'寄出照片（面单照片会自动放在这里）':st==='delivered'?'送达照片':'照片'}（可以不放）</label><input id="sPhoto" type="file" accept="image/*"><p class="note" id="sShot">顾客会在订单页看到这张照片。手机直接拍的照片会有「小街实拍」印章。</p>
  <label for="sMemo">给顾客的话（可以不填）</label>${ps.length?`<div class="chips">${ps.map(p=>`<button type="button" class="chipbtn" data-a="preset" data-t="${esc(p)}">${esc(p)}</button>`).join('')}</div>`:''}
  <input id="sMemo" maxlength="120" placeholder="点上面的现成句子，或者自己写">
  <button class="btn full" type="submit" style="margin-top:12px">确定，改成「${esc(OST[st])}」</button><p class="msg" id="sMsg"></p></form></div>`);
 onBack=null}
function setCode(code,from){const t=$('sTrk');if(!t||!code)return;t.value=code;const g=JalanScan.guess(code),c=$('sCour');if(g&&c&&!c.value)c.value=g;const n=$('scanNote');if(n){n.className='note ok';n.textContent=(from||'读到')+'单号：'+code+(g?'，看起来是 '+g:'')+'。请核对一次再按确定。'}}
function setLabelPhoto(fileOrUrl,shot){const n=$('sShot');if(typeof fileOrUrl==='string'){stepUrl={url:fileOrUrl,shot:shot||null};stepFile=null;if(n)n.textContent='手机传来的面单照片会当寄出照片'+(shot?'（有拍摄时间，会盖实拍印章）':'（没有拍摄时间，会显示非实拍）')+'。';return}
 stepFile=fileOrUrl;stepUrl=null}
sheet.addEventListener('click',async e=>{const b=e.target.closest('button');if(!b)return;const a=b.dataset.a;
 if(a==='preset'){const m=$('sMemo');if(m){m.value=b.dataset.t;m.focus()}return}
 if(a==='scanCam'){stopScanWatch();const box=$('scanBox');box.innerHTML='<video id="scanV" muted style="width:100%;border-radius:12px;background:#000;max-height:50vh;object-fit:cover;margin-top:8px"></video><button class="btn ghost" type="button" data-a="scanOff">不扫了</button>';
  scanStop=await JalanScan.camera($('scanV'),code=>{box.innerHTML='';setCode(code,'扫到')},msg=>{box.innerHTML='';const n=$('scanNote');if(n){n.className='note err';n.textContent=msg}});return}
 if(a==='scanOff'){stopScanWatch();$('scanBox').innerHTML='';return}
 if(a==='scanPhone'){stopScanWatch();const box=$('scanBox');box.innerHTML='<p class="note">正在准备 QR 码…</p>';
  const r=await sb.from('scan_sessions').insert({}).select('id').single();
  if(r.error){box.innerHTML=`<p class="note err">${/scan_sessions|relation|schema/i.test(r.error.message)?'要先在 Supabase 跑 step7.sql 才能用手机扫。':esc(r.error.message)}</p>`;return}
  const sid=r.data.id,url=location.href.split('?')[0].split('#')[0].replace(/[^/]*$/,'')+'scan.html?s='+sid;
  let qr='';try{const Q=await loadQr();const q=Q(0,'M');q.addData(url);q.make();qr=q.createSvgTag({cellSize:5,margin:2,scalable:true})}catch(_){}
  box.innerHTML=`<div class="qrbox">${qr||'<p class="note err">QR 码出不来，请用手机打开下面的链接</p>'}<p class="note">用手机相机扫这个 QR 码，在手机上扫条码或拍面单。扫到后会自动出现在这里。30 分钟内有效。</p>${qr?'':`<p class="note" style="word-break:break-all">${esc(url)}</p>`}</div>`;
  let lastAt='';const apply=row=>{if(!row||row.updated_at===lastAt)return;lastAt=row.updated_at;if(row.code)setCode(row.code,'手机扫到');if(row.photo_url)setLabelPhoto(row.photo_url,row.shot_at);if(row.code||row.photo_url){const q=box.querySelector('.qrbox');if(q)q.innerHTML='<p class="note ok">已经收到手机传来的'+(row.code?'单号':'')+(row.code&&row.photo_url?'和':'')+(row.photo_url?'面单照片':'')+'。</p>'}};
  try{scanSub=sb.channel('scan-'+sid).on('postgres_changes',{event:'UPDATE',schema:'public',table:'scan_sessions',filter:'id=eq.'+sid},p=>apply(p.new)).subscribe()}catch(_){}
  scanTimer=setInterval(async()=>{if(!$('scanBox')){stopScanWatch();return}const {data}=await sb.from('scan_sessions').select('*').eq('id',sid).maybeSingle();apply(data)},2500);return}
});
let qrP=null;function loadQr(){if(window.qrcode)return Promise.resolve(window.qrcode);if(qrP)return qrP;qrP=new Promise((ok,no)=>{const s=document.createElement('script');s.src='https://cdn.jsdelivr.net/npm/qrcode-generator@1.4.4/qrcode.js';s.onload=()=>window.qrcode?ok(window.qrcode):no(new Error('qr'));s.onerror=()=>{qrP=null;no(new Error('qr'))};document.head.appendChild(s)});return qrP}
sheet.addEventListener('change',async e=>{
 if(e.target.id==='sPhoto'){stepFile=e.target.files[0]||null;stepUrl=null;const n=$('sShot');if(n&&stepFile){const sh=await JalanPhoto.exifDate(stepFile);n.textContent=sh?'读到拍摄时间：'+when(sh)+'，会显示「小街实拍」印章。':'读不到拍摄时间，顾客会看到「非实拍」。'}}
 if(e.target.id==='sLabel'){const f=e.target.files[0];if(!f)return;setLabelPhoto(f);const n=$('scanNote'),sn=$('sShot');n.className='note';n.textContent='正在读照片里的条码…';
  const sh=await JalanPhoto.exifDate(f);if(sn)sn.textContent='面单照片会当寄出照片'+(sh?'（有拍摄时间，会盖实拍印章）':'（没有拍摄时间，会显示非实拍）')+'。';
  let code='';try{code=await JalanScan.fromFile(f)}catch(err){n.className='note err';n.textContent=String(err.message||err);return}
  if(code)setCode(code,'照片里读到');else{n.className='note err';n.textContent='照片里读不到条码。可以拍近一点、光线亮一点再试，或者用相机扫，或者自己打单号。'}}});
sheet.addEventListener('submit',async e=>{if(e.target.id!=='stepF')return;e.preventDefault();const f=e.target,btn=f.querySelector('button[type=submit]'),msg=$('sMsg');
 const st=f.dataset.s,x={memo:($('sMemo')?.value||'').trim(),cour:($('sCour')?.value||'').trim(),trk:($('sTrk')?.value||'').replace(/\s/g,'')};
 if(st==='shipped'&&x.trk&&!x.cour){msg.className='msg err';msg.textContent='请选快递公司，顾客才能按「去查件」。';return}
 btn.disabled=true;btn.textContent='处理中…';
 try{if(stepFile){x.shot=await JalanPhoto.exifDate(stepFile);const blob=await JalanPhoto.shrink(stepFile);const path=me.id+'/o'+Date.now()+'.jpg';const up=await sb.storage.from('product-photos').upload(path,blob,{contentType:'image/jpeg',upsert:false});if(up.error)throw up.error;x.photo=sb.storage.from('product-photos').getPublicUrl(path).data.publicUrl}
  else if(stepUrl){x.photo=stepUrl.url;x.shot=stepUrl.shot}}
 catch(err){btn.disabled=false;btn.textContent='再试一次';msg.className='msg err';msg.textContent='照片没有上传成功：'+(err.message||err);return}
 const r=await advance(f.dataset.id,st,x);if(!r.ok){btn.disabled=false;btn.textContent='再试一次';msg.className='msg err';msg.textContent=r.msg;return}
 stopScanWatch();toast(OST[st]+' #'+r.no+'，顾客的订单页会跟着更新');closeAll()});

/* ---------- 启动 ---------- */
async function boot(){const {data}=await sb.auth.getSession();me=data.session?.user||null;
 if(!me){$('outBtn').hidden=true;authView();return}
 $('outBtn').hidden=false;const r=await sb.rpc('is_admin');admin=!!r.data;await render();
 if(!window.__oc){window.__oc=sb.channel('orders').on('postgres_changes',{event:'*',schema:'public',table:'orders'},()=>{clearTimeout(window.__ot);window.__ot=setTimeout(()=>{if(!stack.length)render()},800)}).on('postgres_changes',{event:'UPDATE',schema:'public',table:'merchants'},()=>{clearTimeout(window.__ot);window.__ot=setTimeout(()=>{if(!stack.length)render()},800)}).subscribe()}}
/* ---------- 商店被移除的通知 ---------- */
function rmKey(m){return 'jalan-rm-'+m.id+'-'+(m.removed_at||'')}
const RMSEEN=new Set();function seenRemoved(m){if(RMSEEN.has(rmKey(m)))return true;try{return sessionStorage.getItem(rmKey(m))==='1'}catch(_){return false}}
function removedNotice(m){RMSEEN.add(rmKey(m));try{sessionStorage.setItem(rmKey(m),'1')}catch(_){}const open1=orders.filter(o=>o.merchant_id===m.id&&!['done','cancelled'].includes(o.status)).length;
 open(head('你的店已经被移除')+`<div class="sbd"><div class="card"><p style="margin-top:0"><b>「${esc(m.name)}」已经被金马伦小街移除</b>${m.removed_at?'，日期 '+esc(new Date(m.removed_at).toLocaleDateString('zh-CN')):''}。顾客在小街上已经看不到这间店。</p>
 <p><b>原因：</b>${esc(m.removed_reason||'管理员没有写原因')}</p>
 <p><b>接下来：</b></p><ul style="margin:0 0 8px 18px;padding:0"><li>${open1?'你还有 '+open1+' 张订单没做完，请继续出货，或联系顾客退款。':'你没有还没做完的订单。'}</li><li>订单记录还看得到，在「订单」里。</li><li>不能再上架、修改产品和招牌。</li><li>有问题请联系金马伦小街管理员。</li></ul>
 ${window.JALAN&&JALAN.rentWa?`<a class="btn full" style="display:grid;place-items:center;text-decoration:none" href="https://wa.me/${esc(JALAN.rentWa)}?text=${encodeURIComponent('你好，我的店「'+m.name+'」被移除了，想了解一下。')}" target="_blank" rel="noopener">WhatsApp 联系管理员</a>`:''}
 <button class="btn full ghost" data-a="close">知道了</button></div></div>`)}
/* ---------- 提示和新订单提醒 ---------- */
function toast(t,bad){let el=$('toast');if(!el){el=document.createElement('div');el.id='toast';document.body.appendChild(el)}el.className='toast'+(bad?' bad':'');el.textContent=t;el.hidden=false;void el.offsetWidth;el.classList.add('on');clearTimeout(window.__tt);window.__tt=setTimeout(()=>{el.classList.remove('on')},bad?6000:3500)}
let seenNew=null;
function ding(){try{const C=window.AudioContext||window.webkitAudioContext;if(!C)return;const c=window.__ac||(window.__ac=new C());const o=c.createOscillator(),g=c.createGain();o.frequency.value=880;g.gain.setValueAtTime(.25,c.currentTime);g.gain.exponentialRampToValueAtTime(.001,c.currentTime+.5);o.connect(g);g.connect(c.destination);o.start();o.stop(c.currentTime+.5)}catch(_){}try{navigator.vibrate&&navigator.vibrate([200,100,200])}catch(_){}}
function checkNew(){if(!me||admin&&document.body.dataset.mode==='admin')return;const ids=orders.filter(o=>o.status==='new').map(o=>o.id);
 if(seenNew){const fresh=orders.filter(o=>o.status==='new'&&!seenNew.has(o.id));if(fresh.length){ding();toast('收到新订单 #'+fresh.map(o=>o.no).join('、#')+'，在「订单」里')}}
 seenNew=new Set(ids);document.title=(ids.length?'('+ids.length+') ':'')+document.title.replace(/^\(\d+\) /,'')}
document.addEventListener('click',()=>{try{window.__ac&&window.__ac.resume()}catch(_){}},{passive:true});
setInterval(()=>{if(me&&!stack.length&&document.visibilityState==='visible')render()},30000);
sb.auth.onAuthStateChange((ev)=>{if(ev==='SIGNED_OUT'){me=null}});
boot();
}
