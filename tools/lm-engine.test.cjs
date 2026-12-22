'use strict';
const {test} = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const local = name => path.join(__dirname, name);
const bankFile = local('../Sources/questions.json');
const questions = JSON.parse(fs.readFileSync(bankFile, 'utf8'));
const source = fs.readFileSync(local('lm-core.js'), 'utf8');
const licenseEngine = new Function(source + '\nreturn licenseEngine')();
const sections = ['Licensing','Finances','Employment','Insurance & liens','Contracts','Public works','Safety'];
const clock = (offset=0,h=12,m=0) => new Date(2026, 11, 21 + offset, h, m).getTime();
const t0=clock();
function setup(){
  let seed=123456;
  const e = licenseEngine(questions, () => (seed = (Math.imul(seed,1664525)+1013904223) >>> 0) / 4294967296);
  return {e,s:e.blank()};
}
function counts(e, ids) {
  return sections.map(topic => ids.filter(id=>e.bank.get(id).topic===topic).length);
}
function answer(e,id,correct=true){
  const a=e.bank.get(id).answer;
  return correct ? a : (a+1)%4;
}
function completeOne(e,s,id,now,correct=true){
  assert(e.start(s,'practice',null,now,[id]));
  assert(e.choose(s,answer(e,id,correct),now));
  assert(e.next(s,now));
  assert.equal(s.current.done,true);
}

test('150 distinct bilingual questions, aligned answer slots and HTTPS references',()=>{
  const {e}=setup();
  assert.equal(questions.length,150);
  assert.equal(e.bank.size,150);
  assert.deepEqual(e.topics,sections);
  assert.deepEqual(counts(e,[...e.bank.keys()]),[21,22,28,17,35,7,20]);
  for(const q of questions){
    assert(Number.isInteger(q.id));
    for(const suffix of ['', 'ES']){
      const opts=q['choices'+suffix];
      assert.equal(opts.length,4);
      assert.equal(new Set(opts.map(a=>a.trim().toLowerCase())).size,4);
      assert(opts[q.answer]?.trim());
      for(const field of ['topic','prompt','explanation']) assert(q[field+suffix]?.trim());
    }
    assert.equal(new URL(q.sourceURL).protocol,'https:');
    assert(q.source.trim());
  }
});

test('100-question practice uses exact section weights across repeated draws',()=>{
  const {e,s}=setup();
  const weights=[13,15,20,12,21,5,14];
  for(let n=0;n<12;n++){
    const q=e.pick(s,'full');
    assert.equal(new Set(q).size,100);
    assert.deepEqual(counts(e,q),weights);
    for(const id of q) s.latest[id]=(id+n)%3!==0;
  }
  assert(e.start(s,'full',null,t0));
  assert.equal(s.current.deadline,t0+100*60000);
  assert.equal(e.instant('full'),false);
});

test('diagnostic covers every topic and advances after each answer',()=>{
  const {e,s}=setup();
  assert(e.start(s,'diagnostic',null,t0));
  const r=s.current;
  assert.equal(r.q.length,10);
  assert.equal(new Set(r.q).size,10);
  assert(counts(e,r.q).every(n=>n>=1));
  assert.equal(r.deadline,null);
  assert.equal(e.next(s,t0),false);
  for(const [i,id] of r.q.entries()){
    assert.equal(r.index,i);
    assert(e.choose(s,answer(e,id,i<7),t0));
  }
  assert(r.done);
  assert.deepEqual(e.stats(r),{total:10,right:7,wrong:3,blank:0,answered:10});
  assert.equal(e.missed(s).length,3);
  assert.equal(s.attempts.length,1);
});

test('topic practice prefers mistakes then unseen questions, with a ten-question cap',()=>{
  const {e,s}=setup();
  const topic='Contracts', ids=questions.filter(q=>q.topic===topic).map(q=>q.id);
  s.latest[ids[0]]=false;
  s.latest[ids[1]]=true;
  const q=e.pick(s,'practice',topic);
  assert.equal(q.length,10);
  assert.equal(q[0],ids[0]);
  assert(!q.includes(ids[1]));
  assert(q.every(id=>ids.includes(id)));
  assert.equal(e.pick(s,'practice','Public works').length,7);
  assert(!e.start(s,'practice','unknown',t0));
  assert.equal(s.current,null);
});

test('answer keys survive a language switch, serialization and resume without reshuffling',()=>{
  const {e,s}=setup();
  assert(e.start(s,'mini',null,t0));
  const r=s.current;
  assert.deepEqual(counts(e,r.q),[2,2,2,2,2,2,2]);
  assert.equal(r.deadline,t0+14*60000);
  for(const id of r.q) assert.deepEqual([...r.order[id]].sort(),[0,1,2,3]);
  const id=r.q.find(key=>r.order[key].indexOf(answer(e,key))!==answer(e,key));
  assert(id!==undefined);
  assert(e.jump(s,r.q.indexOf(id),t0));
  const q=e.bank.get(id),slot=r.order[id].indexOf(q.answer);
  assert(e.choose(s,r.order[id][slot],t0));
  e.toggle(r.flags,id);
  e.toggle(s.marks,id);
  s.es=true;
  const restored=e.load(JSON.stringify(s),t0+1000);
  assert.deepEqual(restored,s);
  assert.equal(q.choicesES[restored.current.order[id][slot]],q.choicesES[q.answer]);
  assert.equal(e.stats(restored.current).right,1);
});

test('timed mode supports skips, jumps, revisions and explicit submission at the end',()=>{
  const {e,s}=setup();
  assert(e.start(s,'mini',null,t0));
  const r=s.current,first=r.q[0];
  assert(e.next(s,t0));
  assert.equal(r.index,1);
  assert.equal(e.stats(r).blank,14);
  assert(e.jump(s,13,t0));
  assert(!e.next(s,t0));
  assert(!r.done);
  assert(e.jump(s,0,t0));
  assert(e.choose(s,answer(e,first,false),t0));
  assert.equal(e.stats(r).wrong,1);
  assert(e.choose(s,answer(e,first),t0));
  for(const invalid of [-1,14,0.5,'1']) assert(!e.jump(s,invalid,t0));
  assert(e.end(s,t0+100));
  assert.deepEqual(e.stats(r),{right:1,wrong:0,blank:13,answered:1,total:14});
  assert.equal(s.daily.length,1);
  assert.equal(e.missed(s).length,13);
  assert(!e.end(s,t0+200));
  assert(!e.choose(s,answer(e,first,false),t0+300));
  assert.equal(s.attempts.length,1);
});

test('flags are round-local and bookmarks persist until removed',()=>{
  const {e,s}=setup();
  assert(!e.start(s,'saved',null,t0));
  assert(e.start(s,'mini',null,t0));
  const id=s.current.q[0];
  e.toggle(s.current.flags,id);
  e.toggle(s.marks,id);
  e.toggle(s.marks,-1);
  assert.deepEqual(s.marks,[id]);
  assert(!e.start(s,'full',null,t0));
  assert(e.end(s,t0));
  assert(e.start(s,'saved',null,t0));
  assert.deepEqual(s.current.flags,[]);
  assert.deepEqual(s.current.q,[id]);
  e.toggle(s.marks,id);
  assert.deepEqual(e.pick(s,'saved'),[]);
  assert.deepEqual(s.current.q,[id]);
});

test('deadline rejects late input and expires once, including while the app is closed',()=>{
  const {e,s}=setup();
  assert(e.start(s,'full',null,t0));
  const r=s.current,limit=r.deadline,id=r.q[0];
  assert(e.choose(s,answer(e,id),limit-1));
  const shown=e.load(JSON.stringify(s),limit-1);
  assert(!shown.current.done);
  assert(!e.choose(shown,answer(e,id,false),limit));
  assert(shown.current.expired);
  assert.equal(shown.attempts[0].right,1);
  assert.equal(shown.attempts[0].blank,99);
  const resumed=e.load(JSON.stringify(s),limit+3600000);
  assert(resumed.current.done && resumed.current.expired);
  assert.deepEqual(resumed.daily,[id]);
  assert.equal(e.missed(resumed).length,99);
  assert.equal(e.expire(resumed,limit+3601000),false);
  assert.equal(e.load(JSON.stringify(resumed),limit+3602000).attempts.length,1);
});

test('instant practice locks an answer and moves corrected misses into the review schedule',()=>{
  const {e,s}=setup();
  const id=questions[0].id;
  assert(!e.start(s,'review',null,t0));
  assert(e.start(s,'practice',null,t0,[id,id,-1]));
  assert.deepEqual(s.current.q,[id]);
  for(const option of [-1,4,0.5,'2',null]) assert(!e.choose(s,option,t0));
  assert(!e.jump(s,0,t0));
  assert(e.choose(s,answer(e,id,false),t0));
  assert(!e.choose(s,answer(e,id),t0));
  assert(e.next(s,t0));
  assert.deepEqual(e.missed(s),[id]);
  assert(e.start(s,'review',null,t0));
  assert(e.choose(s,answer(e,id),t0));
  assert(e.next(s,t0));
  assert.deepEqual(e.missed(s),[]);
  assert.deepEqual(s.daily,[id]);
  assert.deepEqual(e.due(s,t0),[]);
  assert.deepEqual(e.due(s,clock(1)),[id]);
});

test('review intervals use local days, early repeats do not advance, and misses reset',()=>{
  const {e,s}=setup(),id=questions[0].id;
  let offset=0;
  for(const [i,days] of [1,3,7,14,30,30].entries()){
    completeOne(e,s,id,clock(offset,23,58));
    assert.deepEqual(s.plan[id],{level:Math.min(i,4),due:e.day(clock(offset+days))});
    completeOne(e,s,id,clock(offset,23,59));
    assert.deepEqual(e.due(s,clock(offset+days-1,23,59)),[]);
    offset+=days;
    assert.deepEqual(e.due(s,clock(offset,0,0)),[id]);
  }
  completeOne(e,s,id,clock(offset),false);
  assert.equal(s.plan[id],undefined);
  assert.deepEqual(e.missed(s),[id]);
  completeOne(e,s,id,clock(offset+1));
  assert.equal(s.plan[id].level,0);
});

test('oldest due items first, up to ten, excluding active errors',()=>{
  const {e,s}=setup(),ids=questions.slice(0,13).map(q=>q.id);
  ids.forEach((id,i)=>{ s.latest[id]=i!==12; s.plan[id]={level:0,due:e.day(t0)-i}; });
  assert.deepEqual(e.due(s,t0),ids.slice(0,12).reverse());
  assert(e.start(s,'due',null,t0));
  assert.deepEqual(s.current.q,ids.slice(2,12).reverse());
});

test('daily progress counts distinct answered cards and resets on a new study day',()=>{
  const {e,s}=setup(),ids=questions.slice(0,2).map(q=>q.id);
  for(let i=0;i<31;i++) completeOne(e,s,ids[i%2],t0+i);
  assert.equal(s.daily.length,2);
  assert.equal(s.attempts.length,30);
  assert.equal(s.attempts[0].at,t0+30);
  assert.equal(s.attempts.at(-1).at,t0+1);
  completeOne(e,s,ids[0],clock(1,0,1));
  assert.equal(s.day,e.day(clock(1)));
  assert.deepEqual(s.daily,[ids[0]]);
});

test('unknown IDs and broken saved rounds are discarded without losing valid progress',()=>{
  const {e,s}=setup(),id=questions[0].id;
  s.marks=[id,id,-100];
  s.daily=[id,id,-101];
  s.latest={[id]:true,[-100]:false};
  s.plan={[id]:{level:0,due:e.day(t0)+1},[-100]:{level:1,due:0}};
  assert(e.start(s,'mini',null,t0));
  s.current.order[s.current.q[0]]=[0,1,2,2];
  const restored=e.load(JSON.stringify(s),t0);
  assert.equal(restored.current,null);
  assert.deepEqual(restored.marks,[id]);
  assert.deepEqual(restored.daily,[id]);
  assert.deepEqual(restored.latest,{[id]:true});
  assert.deepEqual(restored.plan,{[id]:s.plan[id]});
  assert.throws(()=>e.load('{}',t0));
});
