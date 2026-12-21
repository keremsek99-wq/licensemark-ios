'use strict';
// Pure JS tests with injected storage, clock and small HTML sinks. No browser required.
const {test}=require('node:test'), assert=require('node:assert/strict');
const fs=require('node:fs'), path=require('node:path');
const read=f=>fs.readFileSync(path.join(__dirname,f),'utf8');
const scripts=[...read('../preview/LicenseMark.html').matchAll(/<script\b([^>]*)>([\s\S]*?)<\/script\s*>/gi)];
const bank=scripts.find(m=>m[1].includes('application/json'))[2];
const source=scripts.at(-1)[2];
test('The preview includes the tested engine and iOS questions',()=>{
 assert.ok(source.trim().replace(/\r\n/g,'\n').startsWith(read('lm-core.js').trim().replace(/\r\n/g,'\n')));
 assert.deepEqual(JSON.parse(bank),JSON.parse(read('../Sources/questions.json')));
});
const start=Date.UTC(2026,11,21,12);
function app(storage={},now=start,lang='en'){
 const nodes={},events={},actions=new Set();
 function getElementById(id){
  return nodes[id]??={textContent:id==='items'?bank:'',html:'',open:false,
   set innerHTML(html){
    this.html=html;
    for(const m of html.matchAll(/\bonclick="([^"]+)"/g)){
     const code=m[1];new Function(code);
     const handler=code.match(/^([\w$]+)\(/)?.[1];
     assert(handler&&new RegExp('function\\s+'+handler+'\\s*\\(').test(source),'Unknown handler '+code);
     actions.add(handler);
    }
   },
   get innerHTML(){return this.html},
   classList:{toggle(){}},scrollIntoView(){},showModal(){this.open=true},close(){this.open=false}
  };
 }
 const addEventListener=(k,f)=>{events[k]=f};
 const document={getElementById,documentElement:{},addEventListener};
 const window={addEventListener,scrollTo(){}};
 const localStorage={getItem(k){return storage[k]??null},setItem(k,v){storage[k]=v}};
 let current=now;
 class Clock extends Date{static now(){return current}}
 const api=new Function('document','window','localStorage','navigator','setInterval','Date',
  source+'\nreturn {L,get data(){return data},get selection(){return selection},language,home,draw,sources,erase,resetData,intro,begin,exitRound,discardRound,mark,flag,jump,pickOption,nextQuestion,mapSheet,confirmEnd,submitNow,retryNow,showFilter,narrowResults,calcSheet,digit,dismiss,e};'
 )(document,window,localStorage,{language:lang},fn=>{events.tick=fn},Clock);
 return Object.assign(api,{document,nodes,actions,events,storage,setNow(t){current=t},html:()=>nodes.screenMain.innerHTML});
}
test('dashboard, sources, EN/ES selection and independent saved progress',()=>{
 const a=app({},start,'es-MX');assert.equal(a.document.documentElement.lang,'es');
 assert(a.html().includes('Iniciar diagnóstico'));a.language(0);assert(a.html().includes('Start diagnostic'));
 a.sources();assert(a.nodes.modal.open);assert(a.nodes.modal.innerHTML.includes('https://'));a.dismiss();
 a.begin('practice',0);const r=a.data.current,id=r.q[0],x=a.L.bank.get(id);
 a.pickOption(x.answer);a.mark(id);a.language(1);
 assert.equal(a.selection,x.answer);assert(a.html().includes(a.e(x.promptES)));
 assert.deepEqual([...a.html().matchAll(/onclick="pickOption\((\d+)\)"/g)].map(m=>+m[1]),r.order[id]);
 a.nextQuestion();assert(a.html().includes(a.e(x.explanationES)));assert.equal(r.index,0);
 const b=app(a.storage);assert.deepEqual(b.data,a.data);assert(b.html().includes(a.e(x.explanationES)));
 b.exitRound();b.discardRound();assert.equal(b.data.current,null);assert.deepEqual(b.data.marks,[id]);
 b.begin('saved');assert.deepEqual(b.data.current.q,[id]);b.exitRound();b.discardRound();
 b.erase();b.resetData();assert.equal(b.data.es,true);assert.deepEqual(b.data.marks,[]);
});
test('diagnostic, answer feedback, incorrect-only retry and distinct daily goal',()=>{
 const a=app();a.begin('diagnostic');const r=a.data.current;
 for(const [i,id] of r.q.entries()){
  const x=a.L.bank.get(id);assert.equal(r.index,i);
  a.pickOption(i===0?(x.answer+1)%4:x.answer);assert(!a.html().includes('class="explain '));a.nextQuestion();
 }
 assert(r.done);assert(a.html().includes('90%'));assert.equal(a.data.daily.length,10);
 a.showFilter('missed');assert.equal((a.html().match(/class="panel pad stack answercard"/g)||[]).length,1);
 a.retryNow();assert.deepEqual(a.data.current.q,[r.q[0]]);
 const x=a.L.bank.get(r.q[0]);a.pickOption(x.answer);a.nextQuestion();
 assert(a.html().includes(a.e(x.explanation)));a.nextQuestion();
 assert.equal(a.data.attempts.length,2);assert.equal(a.L.missed(a.data).length,0);
 a.home();assert(a.html().includes('10 / 10'));
 const b=app(a.storage,start+86400000);assert(b.html().includes('Time to review'));b.begin('due');
 assert.equal(b.data.current.q.length,10);
});
test('timed navigation, confirmation, result pages and scoped review',()=>{
 const a=app();a.intro('mini');assert(a.nodes.modal.innerHTML.includes('14 min'));a.begin('mini');
 const r=a.data.current;assert.equal(a.nodes.timer.textContent,'14:00');a.flag();a.mark(r.q[0]);a.nextQuestion();
 a.pickOption(a.L.bank.get(r.q[1]).answer);a.mapSheet();assert(a.nodes.modal.innerHTML.includes('13 blank'));
 a.jump(13);a.nextQuestion();assert(a.nodes.modal.open);a.confirmEnd();assert(a.nodes.modal.innerHTML.includes('Blank · 13'));
 a.submitNow();assert.equal(a.data.attempts[0].blank,13);assert.equal(a.data.attempts[0].right,1);
 a.showFilter('all',1);assert(a.html().includes('2/2'));a.showFilter('flag');assert(a.html().includes('Not answered'));
 a.showFilter('save');assert(a.html().includes(a.e(a.L.bank.get(r.q[0]).prompt)));
 a.retryNow();assert.equal(a.data.current.q.length,13);assert(!a.data.current.q.includes(r.q[1]));
});
test('timed deadline survives a reload and closes an open calculator',()=>{
 const a=app();a.intro('full');a.begin('full');const r=a.data.current;assert.equal(r.q.length,100);
 a.pickOption(a.L.bank.get(r.q[0]).answer);a.flag();a.language(1);
 const b=app(a.storage,r.deadline-1500);assert.equal(b.nodes.timer.textContent,'0:02');
 assert.deepEqual(b.data.current,r);b.calcSheet();assert(b.nodes.modal.open);
 b.setNow(r.deadline);b.events.tick();assert(!b.nodes.modal.open);assert(b.html().includes('Se acabó el tiempo'));
 b.events.focus();b.events.visibilitychange();assert.equal(b.data.attempts.length,1);
 assert.equal(b.data.attempts[0].blank,99);
});
test('calculator operations and recovery after a zero divisor do not change answers',()=>{
 const a=app();a.begin('practice');a.calcSheet();
 function calc(keys){for(const key of keys)a.digit(key);return a.nodes.readout.textContent.trim()}
 assert.equal(calc('12000×25%='),'3000');assert.equal(calc('9÷0='),'—');
 assert.equal(calc('9−2='),'7');assert.equal(calc('1.5+2.5='),'4');assert.equal(calc('123⌫'),'12');
 assert.deepEqual(a.data.current.answers,{});
});
test('corrupt storage is preserved until an explicit reset',()=>{
 const k='LicenseMark.practice.v2',store={[k]:'{'},a=app(store);
 assert(a.nodes.warning.textContent);a.language(1);assert.equal(store[k],'{');
 a.resetData();assert.equal(JSON.parse(store[k]).es,true);assert.equal(a.nodes.warning.textContent,'');
});

test('filter blank and incorrect answers within a single topic and clear after retry',()=>{
 const a=app();a.begin('mini');
 const r=a.data.current,x=a.L.bank.get(r.q[0]);
 a.pickOption((x.answer+1)%4);a.submitNow();
 const topic=a.L.topics.indexOf(x.topic);
 a.narrowResults(topic);
 const cards=()=>a.html().split('class="panel pad stack answercard"').length-1;
 assert.equal(cards(),2);
 a.showFilter('wrong');assert.equal(cards(),1);assert(a.html().includes(a.e(x.prompt)));
 a.showFilter('blank');assert.equal(cards(),1);assert(!a.html().includes(a.e(x.prompt)));
 a.narrowResults(topic);a.showFilter('wrong');assert.equal(cards(),1);
 a.narrowResults(topic);a.retryNow();assert.equal(a.data.current.q.length,14);
});
