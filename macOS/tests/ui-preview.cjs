// Dependency-free browser checks; synthetic records never touch application data.
const fs=require('node:fs'),path=require('node:path'),os=require('node:os');
const {spawn}=require('node:child_process');
const {pathToFileURL}=require('node:url');
const assert=require('node:assert/strict');
const root=path.resolve(__dirname,'..');
fs.mkdirSync(path.join(root,'build'),{recursive:true});
const profile=fs.mkdtempSync(path.join(os.tmpdir(),'deskmate-ui-browser-'));
const chrome=spawn('/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',[
 '--headless=new','--remote-debugging-port=0','--no-first-run','--no-default-browser-check',
 '--disable-background-networking',`--user-data-dir=${profile}`,'about:blank'
],{stdio:['ignore','ignore','pipe']});
const delay=ms=>new Promise(r=>setTimeout(r,ms));
let ws,seq=0,pending=new Map(),errors=[];
function command(method,params={}){return new Promise((resolve,reject)=>{
 const id=++seq;pending.set(id,{resolve,reject});ws.send(JSON.stringify({id,method,params}));
});}
async function evaluate(expression){const r=await command('Runtime.evaluate',{expression,returnByValue:true,awaitPromise:true});
 if(r.exceptionDetails)throw Error(JSON.stringify(r.exceptionDetails));return r.result.value;
}
async function shot(name){await delay(250);const r=await command('Page.captureScreenshot',{format:'png'});fs.writeFileSync(path.join(root,'build',name+'.png'),Buffer.from(r.data,'base64'));}
(async()=>{
 let port;
 for(let i=0;i<100;i++){try{port=fs.readFileSync(path.join(profile,'DevToolsActivePort'),'utf8').split('\n')[0];break;}catch{await delay(100);}}
 assert(port,'Browser did not start');
 const tabs=await (await fetch(`http://127.0.0.1:${port}/json/list`)).json();
 ws=new WebSocket(tabs.find(t=>t.type==='page').webSocketDebuggerUrl);
 await new Promise((resolve,reject)=>{ws.onopen=resolve;ws.onerror=reject;});
 ws.onmessage=e=>{const m=JSON.parse(e.data);if(m.id){const p=pending.get(m.id);pending.delete(m.id);m.error?p.reject(Error(JSON.stringify(m.error))):p.resolve(m.result);}else if(m.method==='Runtime.exceptionThrown')errors.push(m.params.exceptionDetails);};
 await command('Page.enable');await command('Runtime.enable');await command('Emulation.setFocusEmulationEnabled',{enabled:true});
 const today=new Date(),key=d=>d.toLocaleDateString('sv-SE');
 const future=n=>{const d=new Date(today);d.setDate(d.getDate()+n);return key(d);};
 const courses=['Veri Yapıları','Yazılım Mühendisliği','Bilgisayar Ağları'].map((name,i)=>({
  id:'course-'+i,name,code:['CENG 201','CENG 302','CENG 305'][i],color:['#3b9cff','#25ce9a','#ff7849'][i],
  assessments:[{id:'exam-'+i,title:['Ağaçlar ve çizgeler','Dönem projesi','Ağ katmanı quiz'][i],type:['Vize','Proje','Quiz'][i],date:future(i+1),done:false}],
  slides:[{id:'slide-'+i,title:'Haftalık ders notları',total:80,done:25+i*15}],todos:[],absence:{limit:8,unit:'session'}
 }));
 const data={courses,sessions:Array.from({length:12},(_,i)=>{const d=new Date(today);d.setDate(d.getDate()-i%2);d.setHours(10+i%5,0,0,0);return{id:'session-'+i,courseId:courses[i%3].id,date:d.toISOString(),seconds:1500+i*60};}),schedule:[{id:'slot',courseId:'course-0',day:(today.getDay()+6)%7+1,start:'09:00',end:'10:30',kind:'lecture',hours:2,room:'Derslik 204'},{id:'late-slot',courseId:'course-1',day:(today.getDay()+6)%7===0?2:1,start:'16:00',end:'17:00',kind:'lecture',hours:1}],settings:{theme:'light',focusMinutes:25,notificationsEnabled:false,soundEnabled:false},personalNotes:[{id:'note-1',text:'Proje teslimini kontrol et',pinned:true,done:false,createdAt:today.toISOString()},{id:'note-2',text:'Ders notlarını gözden geçir',done:false,createdAt:today.toISOString()}],archives:[],attendance:[]};
 await command('Page.addScriptToEvaluateOnNewDocument',{source:`let previewDisk=${JSON.stringify(JSON.stringify(data))};window.prompt=(action,value)=>{if(action==='dersodak:load')return JSON.stringify({value:previewDisk});if(action==='dersodak:save')previewDisk=value;return JSON.stringify({value:action==='dersodak:history-list'?[]:true});};window.alert=message=>{throw Error(message)};`});
 await command('Emulation.setDeviceMetricsOverride',{width:1440,height:1000,deviceScaleFactor:1,mobile:false});
 await command('Page.navigate',{url:pathToFileURL(path.join(root,'index.html')).href});
 for(let i=0;i<50;i++){if(await evaluate('!!document.querySelector(".week-panel")'))break;await delay(100);}
 assert(await evaluate('!!document.querySelector(".week-panel")'),'Dashboard failed to render');
 assert.equal(await evaluate('getComputedStyle(document.documentElement).getPropertyValue("--primary").trim()'),'#2f3eaa');
 await evaluate(`document.querySelector('[data-route="stats"]').click()`);
 assert(await evaluate(`(() => {
  const column=document.querySelector('button.stats-chart-column');
  const detail=document.querySelector('#stats-bucket-detail');
  column.click();
  const matches=[...column.querySelectorAll('.stats-course-segment')].every(segment=>
   [...detail.querySelectorAll('li')].some(row=>row.textContent===segment.title.replace(': ','')));
  const opened=column.getAttribute('aria-expanded')==='true'&&detail.querySelectorAll('li').length>1&&matches;
  column.click();
  return opened&&detail.children.length===0&&column.getAttribute('aria-expanded')==='false';
 })()`),'Clicking a populated column must show its course durations and toggle closed');
 console.log('PASS: chart column opens and closes the per-course duration breakdown.');
 await evaluate(`document.querySelector('[data-route="home"]').click()`);
 assert(await evaluate(`(() => {
  const column=document.querySelector('button.week-day');
  const detail=document.querySelector('#home-bucket-detail');
  const before=document.querySelector('.week-panel').offsetHeight;
  column.click();
  const durations=[...column.querySelectorAll('.week-stack span')].map(segment=>segment.title.replace(': ',''));
  const rows=[...detail.querySelectorAll('li')].map(row=>row.textContent);
  const opened=rows.length>1&&rows.join('|')===durations.join('|')&&
   getComputedStyle(detail).position==='absolute'&&document.querySelector('.week-panel').offsetHeight===before;
  column.click();
  return opened&&detail.children.length===0&&column.getAttribute('aria-expanded')==='false';
 })()`),'Home chart must show and toggle course durations without growing');
 console.log('PASS: home chart shows and toggles course durations without growing.');
 await command('Emulation.setDeviceMetricsOverride',{width:400,height:370,deviceScaleFactor:1,mobile:false});
 for(const route of ['home','courses','focus','stats','calendar','program','settings']){
  await evaluate(`${route==='program'? "document.querySelector('.nav-btn[data-route=calendar]').click();":''}document.querySelector('[data-route="${route}"]').click()`);
  assert(await evaluate('document.documentElement.scrollWidth<=innerWidth+1'),`${route}: horizontal overflow in compact window`);
 }
 console.log('PASS: compact window navigation without horizontal page overflow.');
 await command('Emulation.setDeviceMetricsOverride',{width:1440,height:1000,deviceScaleFactor:1,mobile:false});
 await evaluate(`document.querySelector('[data-route="home"]').click()`);
 await shot('ui-home-light');
 await command('Emulation.setDeviceMetricsOverride',{width:1200,height:800,deviceScaleFactor:1,mobile:false});
 assert(await evaluate(`document.querySelector('.home-layout').getBoundingClientRect().bottom<=innerHeight-36`),'Home content extends below the status bar at 1200×800');
 assert(await evaluate(`document.querySelector('.sidebar .top-actions')!==null&&!document.querySelector('.top .top-actions')`),'Date and clock must sit beside the logo');
 assert(await evaluate(`document.querySelector('.week-track').getBoundingClientRect().height>=150`),'Weekly chart columns must retain visual height');
 assert(await evaluate(`[...document.querySelectorAll('.home-dates-stack .exam-item')].every(item=>
  item.querySelector('.exam-date').getBoundingClientRect().right<item.querySelector('.exam-info').getBoundingClientRect().left
 )`),'Exam dates must never overlap their descriptions');
 assert(await evaluate(`(() => {
  const buttons=[...document.querySelectorAll('.today-lesson-row .today-attendance-btn')];
  return buttons.length===2&&buttons.every(b=>b.querySelector('svg')&&b.getBoundingClientRect().top===buttons[0].getBoundingClientRect().top);
 })()`),'Attendance icons must align on the same row');

 await evaluate(`document.querySelector('[data-route="focus"]').click()`);
 assert(await evaluate(`document.querySelector('.timer-panel').getBoundingClientRect().width/document.querySelector('.timer-layout').getBoundingClientRect().width>.75`),'Timer must dominate the desktop workspace');
 assert(await evaluate(`(() => {
  const ring=document.querySelector('#timer-ring'),panel=document.querySelector('.timer-panel');
  const center=element=>{const bounds=element.getBoundingClientRect();return bounds.left+bounds.width/2;};
  return Math.abs(center(ring)-center(panel))<2&&getComputedStyle(ring).outlineColor==='rgb(59, 156, 255)'&&document.querySelector('.focus-course-name').textContent==='Veri Yapıları';
 })()`),'Clock must be centered and use the selected course name and color');
 assert(await evaluate(`document.querySelector('.timer-layout>.stack').getBoundingClientRect().top>=document.querySelector('.timer-panel').getBoundingClientRect().bottom`),'Study summaries must sit beneath the clock');
 await evaluate(`document.querySelector('[data-route="home"]').click()`);
 assert(await evaluate(`document.fonts.load('600 14px "Plus Jakarta Sans"','ÇĞİÖŞÜçğıöşü').then(fonts=>fonts.some(font=>font.status==='loaded'))`),'Bundled font must load');
 await shot('ui-home-compact');
 await evaluate(`document.querySelector('[data-route="calendar"]').click()`);
 assert(await evaluate(`document.querySelector('.calendar-grid').getBoundingClientRect().bottom<=innerHeight-36`),'The entire month must fit above the status bar');
 await evaluate(`document.querySelector('[data-route="stats"]').click()`);
 assert(await evaluate(`!!document.querySelector('.stats-content .section-head .stats-week-navigation')`),'Week controls belong in the chart header');
 await evaluate(`document.querySelector('.nav-btn[data-route=calendar]').click();document.querySelector('.calendar-view-switch [data-route=program]').click()`);
 assert(await evaluate(`(() => {
  const grid=document.querySelector('.timetable-viewport');
  const late=document.querySelector('[data-id="late-slot"].timetable-card');
  return grid.scrollHeight<=grid.clientHeight+1 && late.getBoundingClientRect().bottom<=innerHeight-36;
 })()`),'An eight-hour schedule must fit without vertical scrolling at 1200×800');
 await command('Emulation.setDeviceMetricsOverride',{width:1440,height:1000,deviceScaleFactor:1,mobile:false});
 await evaluate(`document.querySelector('[data-route="stats"]').click()`);
 for(const range of ['week','month','last30','term']){
  await evaluate(`document.querySelector('[data-action="stats-range"][data-range="${range}"]').click()`);
  const segments=await evaluate(`Array.from(document.querySelectorAll('.stats-course-segment')).map(s=>({id:s.dataset.course,seconds:Number(s.dataset.seconds),color:s.style.backgroundColor}))`);
  assert(segments.length>0,`${range}: missing course-colored chart segments`);
  for(const segment of segments){
   assert(segment.seconds>0);const course=courses.find(c=>c.id===segment.id);assert(course);
   const hex=course.color.slice(1);const rgb=[0,2,4].map(i=>parseInt(hex.slice(i,i+2),16));
   assert.equal(segment.color,`rgb(${rgb.join(', ')})`,'Course chart color differs from the course palette');
  }
  const rendered=segments.reduce((n,s)=>n+s.seconds,0);
  const start=new Date(today);start.setHours(0,0,0,0);
  if(range==='week')start.setDate(start.getDate()-((start.getDay()+6)%7));
  else if(range==='month')start.setDate(1);
  else if(range==='last30')start.setDate(start.getDate()-29);
  const expected=data.sessions.filter(s=>new Date(s.date)<=today&&(range==='term'||new Date(s.date)>=start)).reduce((n,s)=>n+s.seconds,0);
  assert.equal(rendered,expected,`${range}: chart lost/duplicated study time`);
 }
 await evaluate(`document.querySelector('[data-action="stats-range"][data-range="week"]').click()`);
 await evaluate(`document.querySelector('[data-chart-course="course-0"]').focus({preventScroll:true})`);
 assert(await evaluate(`[...document.querySelectorAll('.stats-course-segment')].every(segment=>segment.classList.contains('course-dimmed')===(segment.dataset.course!=='course-0'))`),'Keyboard focus must isolate the selected course');
 await evaluate(`document.activeElement.blur()`);
 assert(!await evaluate(`document.querySelector('.course-dimmed')!==null`),'Leaving a course must restore all chart segments');

 for(const width of [1440,1024,768,375]){
  await command('Emulation.setDeviceMetricsOverride',{width,height:1000,deviceScaleFactor:1,mobile:false});
  for(const route of ['home','courses','focus','stats','calendar','program','settings']){
   await evaluate(`${route==='program'? "document.querySelector('.nav-btn[data-route=calendar]').click();":''}document.querySelector('[data-route="${route}"]').click()`);
   assert(await evaluate('document.querySelector("#content").textContent.trim().length>0'),route);
   const overflow=await evaluate('document.documentElement.scrollWidth>innerWidth+1');
   assert(!overflow,`${route}: horizontal page overflow at ${width}`);
  }
  await evaluate(`document.querySelector('[data-route="courses"]').click();document.querySelector('[data-action="open-course"]').click()`);
  assert(await evaluate('document.querySelector("#page-eyebrow").textContent==="DERS DETAYI"'),'Course detail failed');
  assert(!await evaluate('document.documentElement.scrollWidth>innerWidth+1'),`detail: overflow at ${width}`);
 }
 await command('Emulation.setDeviceMetricsOverride',{width:1440,height:1000,deviceScaleFactor:1,mobile:false});
 await evaluate(`document.querySelector('[data-route="home"]').click();document.documentElement.dataset.theme='dark'`);
 await shot('ui-home-dark');
 await evaluate(`document.querySelector('[data-route="courses"]').click();document.documentElement.dataset.theme='light'`);
 await shot('ui-courses-light');
 for(const route of ['focus','calendar','program','stats','settings']){await evaluate(`${route==='program'? "document.querySelector('.nav-btn[data-route=calendar]').click();":''}document.querySelector('[data-route="${route}"]').click()`);await shot('ui-'+route+'-light');}
 for(const route of ['courses','focus','settings']){
  await evaluate(`document.querySelector('[data-route="${route}"]').click();document.documentElement.dataset.theme='dark'`);
  await shot('ui-'+route+'-dark');
 }
 await command('Emulation.setEmulatedMedia',{features:[{name:'prefers-reduced-motion',value:'reduce'}]});
 assert.equal(await evaluate('getComputedStyle(document.querySelector(".nav-btn")).transitionDuration'),'0s');
 assert.deepEqual(errors,[],'Browser runtime exceptions');
 console.log('PASS: compact home at 1200×800; timer uses >75% of desktop workspace; correct course colors and exact chart totals in all 4 date ranges; 8 screens × 4 widths; light/dark; reduced motion; no overflow/runtime exceptions.');
})().catch(e=>{console.error(e);process.exitCode=1;}).finally(async()=>{
 if(ws)ws.close();chrome.kill();await new Promise(r=>chrome.once('exit',r));fs.rmSync(profile,{recursive:true,force:true,maxRetries:5,retryDelay:150});
});
