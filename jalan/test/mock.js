// 只给测试页用：假装已经登入（不会写进资料库，不会真的下单）。小街上其他人的位置用真的 Realtime（测试频道）。
(function(){var Q=new URLSearchParams(location.search),name=Q.get('name')||'测试A',pc=Q.get('pc')||'girl',pet=Q.get('pet')!=='0',guest=Q.get('guest')==='1';
var prof={id:'p',display_name:name,phone:'0123456789',address:'Brinchang 19号',player_char:pc,pet:pet,points:0};
var ord=[{no:2,status:'shipped',items:[{name:'高原红茶 一包',qty:2}],total:24,quote:false,token:'00000000-0000-0000-0000-000000000002',created_at:'2026-12-26T09:30:00Z',shop:'KEDAI 19',stall:1},
 {no:1,status:'new',items:[{name:'草莓 一盒',qty:1}],total:15,quote:false,token:'00000000-0000-0000-0000-000000000001',created_at:'2026-12-26T08:10:00Z',shop:'KEDAI 19',stall:1}];
var real=window.supabase.createClient;window.supabase.createClient=function(u,k){var c=real(u,k,{auth:{persistSession:false,autoRefreshToken:false,detectSessionInUrl:false}});
 var user={id:'preview-'+name,email:'preview@example.com'};
 c.auth.getSession=function(){return Promise.resolve({data:{session:guest?null:{user:user}}})};c.auth.onAuthStateChange=function(){};c.auth.signOut=function(){return Promise.resolve({})};
 c.auth.signInWithPassword=c.auth.signUp=function(){return Promise.resolve({data:{session:{user:user}},error:null})};
 var from=c.from.bind(c);c.from=function(t){if(t!=='customers')return from(t);var o={select:function(){return o},eq:function(){return o},maybeSingle:function(){return Promise.resolve({data:Q.get('new')==='1'?null:prof,error:null})}};return o};
 var rpc=c.rpc.bind(c);c.rpc=function(n,a){if(n==='my_orders')return Promise.resolve({data:ord,error:null});if(n==='customer_save'){prof={id:'p',display_name:a.p_name,phone:a.p_phone,address:a.p_address,player_char:a.p_char,pet:a.p_pet,points:0};return Promise.resolve({data:null,error:null})}
  if(n==='claim_orders')return Promise.resolve({data:0,error:null});if(n==='place_order')return Promise.resolve({data:[{order_no:3,order_total:12,quote:false,order_token:'00000000-0000-0000-0000-000000000003'}],error:null});return rpc(n,a)};
 return c}})();
