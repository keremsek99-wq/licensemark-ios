'use strict';
// Civil-day review spacing. The exam clock, in contrast, is an absolute timestamp.
function licenseEngine(items,rand=Math.random){
 const bank=new Map(items.map(x=>[x.id,x])),topics=[...new Set(items.map(x=>x.topic))],weights=[13,15,20,12,21,5,14],intervals=[1,3,7,14,30];
 const modes=['diagnostic','practice','mini','full','review','saved','due'];
 const day=(ms=Date.now())=>{const d=new Date(ms);return Date.UTC(d.getFullYear(),d.getMonth(),d.getDate())/86400000};
 const key=()=>String(Date.now())+'-'+rand().toString(36).slice(2);
 const blank=()=>({latest:{},marks:[],plan:{},attempts:[],current:null,daily:[],day:null,es:false});
 const known=id=>bank.has(id),isOpt=i=>Number.isInteger(i)&&i>=0&&i<4;
 const shuffled=a=>{a=[...a];for(let i=a.length-1;i>0;i--){let j=Math.floor(rand()*(i+1));[a[i],a[j]]=[a[j],a[i]]}return a};
 const timed=mode=>mode==='mini'||mode==='full',instant=mode=>!timed(mode)&&mode!=='diagnostic';
 const missed=s=>items.filter(x=>s.latest[x.id]===false).map(x=>x.id);
 const due=(s,now=Date.now())=>items.filter(x=>s.plan[x.id]?.due<=day(now)&&s.latest[x.id]===true).map(x=>x.id).sort((a,b)=>s.plan[a].due-s.plan[b].due||a-b);
 function pick(s,mode,topic=null,now=Date.now()){
  if(mode==='saved')return shuffled(s.marks);
  if(mode==='review')return shuffled(missed(s));
  if(mode==='due')return due(s,now).slice(0,10);
  const list=items.map(x=>x.id),rank=id=>s.latest[id]===false?0:s.latest[id]===undefined?1:2;
  const ordered=a=>shuffled(a).sort((a,b)=>rank(a)-rank(b));
  const ids=t=>list.filter(id=>bank.get(id).topic===t);
  if(mode==='practice'&&topic!==null)return ordered(ids(topic)).slice(0,10);
  const q=topics.flatMap((t,i)=>(timed(mode)?shuffled(ids(t)):ordered(ids(t))).slice(0,mode==='full'?weights[i]:mode==='mini'?2:1));
  if(q.length<10)q.push(...ordered(list.filter(id=>!q.includes(id))).slice(0,10-q.length));
  return shuffled(q)
 }
 function start(s,mode,topic=null,now=Date.now(),custom=null){
  if(s.current&&!s.current.done||!modes.includes(mode))return false;
  let q=custom?[...new Set(custom.filter(known))]:pick(s,mode,topic,now);
  if(!q.length)return false;
  s.current={key:key(),mode,q,index:0,order:Object.fromEntries(q.map(id=>[id,shuffled([0,1,2,3])])),answers:{},flags:[],deadline:timed(mode)?now+(mode==='mini'?14:100)*60000:null,done:false,expired:false};
  return true
 }
 function stats(r,ids=r.q){
  const right=ids.filter(id=>r.answers[id]===bank.get(id).answer).length,blank=ids.filter(id=>!isOpt(r.answers[id])).length;
  return {right,blank,wrong:ids.length-right-blank,total:ids.length,answered:ids.length-blank}
 }
 function end(s,now=Date.now()){
  const r=s.current;if(!r||r.done)return false;
  r.done=true;r.expired=r.deadline!==null&&now>=r.deadline;
  const d=day(now);
  if(s.day!==d){s.day=d;s.daily=[]}
  for(const id of r.q){
   if(isOpt(r.answers[id])&&!s.daily.includes(id))s.daily.push(id);
   s.latest[id]=r.answers[id]===bank.get(id).answer;
   if(!s.latest[id])delete s.plan[id];
   else if(!s.plan[id]||s.plan[id].due<=d){
    const level=Math.min(intervals.length-1,(s.plan[id]?.level??-1)+1);
    s.plan[id]={level,due:d+intervals[level]}
   }
  }
  s.attempts.unshift({key:r.key,at:now,mode:r.mode,...stats(r)});
  s.attempts.length=Math.min(s.attempts.length,30);return true
 }
 function expire(s,now=Date.now()){const r=s.current;return !!r&&!r.done&&r.deadline!==null&&now>=r.deadline&&end(s,now)}
 function choose(s,choice,now=Date.now()){
  const r=s.current;if(!r||r.done||expire(s,now)||!isOpt(choice))return false;
  const id=r.q[r.index];if(!timed(r.mode)&&isOpt(r.answers[id]))return false;
  r.answers[id]=choice;
  if(r.mode==='diagnostic')next(s,now);
  return true
 }
 function next(s,now=Date.now()){
  const r=s.current;if(!r||r.done||expire(s,now))return false;
  if(!timed(r.mode)&&!isOpt(r.answers[r.q[r.index]]))return false;
  if(r.index<r.q.length-1){r.index++;return true}
  if(!timed(r.mode))return end(s,now);
  return false
 }
 function jump(s,i,now=Date.now()){const r=s.current;if(!r||r.done||expire(s,now)||!timed(r.mode)||!Number.isInteger(i)||i<0||i>=r.q.length)return false;r.index=i;return true}
 function toggle(a,id){if(!known(id))return;const j=a.indexOf(id);if(j===-1)a.push(id);else a.splice(j,1)}
 function load(json,now=Date.now()){
  const s=JSON.parse(json);
  if(!s||!Array.isArray(s.marks)||!s.latest||!s.plan||!Array.isArray(s.attempts)||!Array.isArray(s.daily))throw Error('invalid study data');
  s.marks=[...new Set(s.marks.filter(known))];s.daily=[...new Set(s.daily.filter(known))];
  s.latest=Object.fromEntries(Object.entries(s.latest).filter(([id,a])=>known(+id)&&typeof a==='boolean'));
  s.plan=Object.fromEntries(Object.entries(s.plan).filter(([id,a])=>known(+id)&&a&&Number.isInteger(a.due)&&Number.isInteger(a.level)&&a.level>=0&&a.level<5));
  const r=s.current;
  if(r&&!(modes.includes(r.mode)&&Array.isArray(r.q)&&r.q.length>0&&r.q.length===new Set(r.q).size&&r.q.every(id=>known(id)&&Array.isArray(r.order?.[id])&&r.order[id].length===4&&new Set(r.order[id]).size===4&&r.order[id].every(isOpt))&&Number.isInteger(r.index)&&r.index>=0&&r.index<r.q.length&&r.answers&&Object.entries(r.answers).every(([id,a])=>r.q.includes(+id)&&isOpt(a))&&Array.isArray(r.flags)&&r.flags.every(id=>r.q.includes(id))&&(timed(r.mode)?Number.isFinite(r.deadline):r.deadline===null)))s.current=null;
  expire(s,now);return s
 }
 return {bank,topics,weights,intervals,day,blank,timed,instant,due,missed,pick,start,stats,end,expire,choose,next,jump,toggle,load}
}
