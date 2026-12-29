import assert from 'node:assert/strict';
import test from 'node:test';
import {handle,job,model,parseInput,reserve,resultOf,Failure} from '../src/writer.mjs';
import {verifyMember} from '../src/member.mjs';

const draft = {category:'Local Help', mode:'write',text:'mko maid chaiye'};
const suggestion = 'Mujhe ghar ke kaam ke liye ek maid chahiye. Koi madad kar sakta hai?';
function request(body=draft, token='mock-token') {
  return new Request('https://test.invalid/v1/post', {
    method:'POST',
    headers:{'Content-Type':'application/json; charset=utf-8',...(token?{Authorization:'Bearer '+token}:{})},
    body:JSON.stringify(body)
  });
}
function deps() {
  return {member:async t=>{assert.equal(t,'mock-token');return 'member';},
    take:async uid=>{assert.equal(uid,'member');return {ok:true,remaining:4};},
    generate:async(m,input)=>{
      assert.equal(m,model);
      assert.equal(input.messages.length,2);
      assert.equal(input.stream,false);
      return {choices:[{message:{content:suggestion},finish_reason:'stop'}]};
    }};
}
test('writer accepts only text, category and an allowed action',async()=>{
  const handler=deps();
  let calls=0;
  const fake=handler.generate;
  handler.generate=async(m,data)=>{
    calls++;
    assert.deepEqual(JSON.parse(data.messages[1].content),{category:draft.category,draft:draft.text});
    assert.ok(!JSON.stringify(data).includes('no-leak'));
    return fake(m,data);
  };
  const r=await handle(request({...draft,uid:'no-leak',location:'no-leak',admin:true}),handler);
  assert.equal(r.status,200);
  assert.equal(r.headers.get('cache-control'),'no-store');
  assert.deepEqual(await r.json(),{text:suggestion,remaining:4});
  assert.equal(calls,1);
});
test('translation selects one language and retains Unicode',()=>{
  for (const [language,pattern] of [['hi',/Devanagari/],['en',/English/],['hinglish',/Hinglish/]]) {
    const input=parseInput({...draft,mode:'translate',language});
    assert.match(job(input).messages[0].content,pattern);
    assert.equal(resultOf({response:'घर के लिए मदद चाहिए।'},input),'घर के लिए मदद चाहिए।');
  }
  assert.match(job(parseInput({...draft,mode:'improve'})).messages[0].content,/Polish/);
});
test('bad requests fail before inference or quota reservation',async()=>{
  let count=0;
  const h={...deps(),take:()=>{count++;throw Error('fail');}};
  for(const x of [{text:' '},{category:'Other'},{text:'x'.repeat(501)},
    {category:'Learn & Teach',text:'x'.repeat(481)},{mode:'unknown'},
    {mode:'translate',language:'unknown'},{text:'x@example.com'},{text:'contact 98765 43210'},
    {text:'https://test.invalid'},{text:'foo'.repeat(5000)}]){
    const r=await handle(request({...draft,...x}),h);
    assert.ok([400,413,422].includes(r.status));
  }
  assert.equal(count,0);
});
test('missing, invalid and suspended users cannot use AI',async()=>{
  const h=deps();
  assert.equal((await handle(request(draft,''),h)).status,401);
  await assert.rejects(verifyMember('invalid','demo-localby'),e=>e.status===401);
  for (const status of [401,403]) {
    const r=await handle(request(),{...h,member:()=>{throw new Failure(status,'blocked');}});
    assert.equal(r.status,status);
  }
});
test('five attempts per member per IST day, including regenerate, and cooldown',()=>{
  let at=Date.parse('2026-12-29T18:29:30Z');
  let state=null;
  for(let i=0;i<5;++i) {
    const x=reserve(state,at);
    assert.equal(x.remaining,4-i);
    assert.equal(reserve(x.counter,at+10).code,i===4?'daily':'slow');
    state=x.counter;
    at+=2000;
  }
  assert.equal(reserve(state,Date.parse('2026-12-29T18:29:59Z')).code,'daily');
  assert.equal(reserve(state,Date.parse('2026-12-29T18:30:00Z')).remaining,4);
  assert.equal(reserve(null,at).remaining,4);
});
test('no model fallback when quotas are reached',async()=>{
  let used=0;
  const r=await handle(request(),{...deps(),take:async()=>({ok:false,code:'daily'}),generate:()=>{used++;}});
  assert.equal(r.status,429);assert.equal(used,0);
  const down=await handle(request(),{...deps(),generate:()=>{used++;throw Error('provider error');}});
  assert.equal(down.status,503);assert.equal(used,1);
  assert.deepEqual(await down.json(),{code:'offline'});
});
test('invalid drafts, truncated output, new numbers and contact details are rejected',()=>{
  const input=parseInput(draft);
  for (const response of ['SKIP','', 'mujhe 5000 ki maid chahiye','Call 9876543210',
    'a'.repeat(501),'contact help@email.com','<think>hidden</think>']){
    assert.throws(()=>resultOf({response},input),Failure);
  }
  assert.throws(()=>resultOf({choices:[{message:{content:suggestion},finish_reason:'length'}]},input),Failure);
  assert.throws(()=>resultOf({response:'त'.repeat(481)},parseInput({...draft,category:'Learn & Teach'})),Failure);
  assert.equal(resultOf({response:'रोज २ घंटे चाहिए'},parseInput({...draft,text:'2 hrs needed'})),'रोज २ घंटे चाहिए');
});
test('health is local and never calls a model',async()=>{
  const r=await handle(new Request('https://test.invalid/health'),{});
  assert.equal(r.status,200);assert.equal((await r.json()).service,'localby-post-ai');
});
