// Exercise layout and actions with mocked LuCI interfaces; not a browser render.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const file = path.join(__dirname, '../package/luci-app-xqled/htdocs/luci-static/resources/view/xqled/settings.js');
let count = 0, writable = true, current = 'online', running = 1, configured = 1, autostart = 1, mode = '', remaining = 0, ledMode = 'blue', failStatus = false, refresh, section, mapTitle, mapDescription;
const calls = [];
const check = (v, message) => { assert.ok(v, message); console.log('PASS: ' + message); count++; };
const E = (tag, attrs, children) => ({tag, attrs, style: {}, setAttribute(k,v) {this.attrs[k]=v;}, children: children || [], disabled: !!attrs?.disabled, textContent: (children || []).filter(x => typeof x === 'string').join('')});
const find = (n, tag) => Array.isArray(n) ? n.flatMap(x => find(x, tag)) : n && typeof n === 'object' ? [...(n.tag === tag ? [n] : []), ...find(n.children, tag)] : [];
const form = {Map: class {constructor(config, title, description){mapTitle=title;mapDescription=description;} section() {return section = {tabs: {}, fields: [], tab(n,t) {this.tabs[n]=t;}, taboption(tab,type,name) {const o={tab,type,name,depends(){}};this.fields.push(o);return o;}};} render(){return Promise.resolve(E('form',{}, section.fields.filter(o=>o.renderWidget).map(o=>o.renderWidget())));}}, Flag: 'flag', NamedSection: 'named', Value: 'value', DummyValue: 'dummy'};
const rpc = {declare: ({method}) => async arg => {
  if(method==='status'){if(failStatus)throw new Error('RPC failed');return {state:current,test_mode:mode,test_remaining:remaining,led_mode:ledMode};}
  if(method==='service_status')return {version:'0.1.6-r1',running,configured,autostart};
  calls.push([method,arg]);
  if(method==='test'){mode=arg==='auto'?'':'test_'+arg;remaining=arg==='auto'?0:10;}
  if(method==='service_action'){if(arg==='stop') {running=0;current='inactive';} if(arg==='start'||arg==='restart'){running=1;current='online';} if(arg==='enable')autostart=1;if(arg==='disable')autostart=0;}
  return {accepted:true};
}};
const view = new Function('view','form','rpc','poll','widgets','L','E','_',fs.readFileSync(file,'utf8'))({extend:x=>x},form,rpc,{add:f=>refresh=f},{NetworkSelect:'network'},{hasViewPermission:()=>writable},E,x=>x);
(async()=>{
const root=await view.render(); const buttons=find(root,'button');const button=label=>buttons.find(b=>b.textContent===label);
check(root.children[0].children[0].textContent==='Internet LED - Status','Header above configuration');
check(section.tabs.settings==='Service options'&&section.tabs.testing==='Testing'&&section.tabs.information==='Information' && Object.keys(section.tabs).length===3,'Native tabs declared');
check(section.fields.filter(f=>f.tab==='settings').length===12,'All settings retained');
check(section.fields.filter(f=>f.tab==='testing').length===1 && section.fields.find(f=>f.tab==='testing').name==='_tester','Tester only in Testing tab');
check(mapTitle===undefined&&mapDescription===undefined,'Redundant configuration header removed');
const infoFields=section.fields.filter(f=>f.tab==='information');
check(infoFields.length===1&&infoFields[0].name==='_information'&&infoFields[0].type==='dummy','Information tab is read-only');
const legend=infoFields[0].renderWidget();
check(find(legend,'strong').map(n=>n.textContent).join('|')==='Solid blue|Solid purple|Solid amber|Blinking amber|Blinking purple|Off','All six LED meanings listed');
check(find(legend,'button').length===0,'No service or testing controls in Information');
check(find(legend,'p').some(n=>n.textContent.includes('do not verify DNS')),'ICMP limitations retained in Information');
check(buttons.length===12,'Five service and seven test buttons');
check(button('Start').disabled&&!button('Stop').disabled&&button('Enable').disabled&&!button('Disable').disabled,'Running and autostart button states');
await button('Solid purple').attrs.click();check(calls.at(-1).join(',')==='test,purple','Test RPC called');
await button('Restore automatic mode').attrs.click();check(calls.at(-1).join(',')==='test,auto','Cancel RPC called');
await button('Stop').attrs.click();check(calls.at(-1).join(',')==='service_action,stop'&&!button('Start').disabled&&button('Solid blue').disabled,'Stop refreshes service and tester controls');
await button('Start').attrs.click();check(!button('Solid blue').disabled,'Start restores tester controls');
await button('Disable').attrs.click();check(!button('Enable').disabled&&!button('Stop').disabled,'Disable autostart leaves monitor running');
await button('Enable').attrs.click();check(button('Enable').disabled,'Enable autostart reflected');
writable=false;await refresh();check(buttons.every(b=>b.disabled),'Read-only users cannot operate controls');
writable=true;current='leds_off';await refresh();check(button('Solid blue').disabled,'Global LED off disables tester');
configured=0;running=0;current='disabled';await refresh();check(button('Start').disabled,'Disabled UCI monitor cannot start');
const dot=find(root,'span').find(n=>n.attrs.role==='img');
check(!!dot,'Header includes an accessible LED dot');
configured=1;running=1;current='online';ledMode='blue';await refresh();
check(dot.style.backgroundColor==='#4099f4'&&dot.attrs.title==='Solid blue','Online dot is blue');
current='no_internet';ledMode='purple';await refresh();check(dot.style.backgroundColor==='#ac73e6','No Internet dot is purple');
current='discovery';ledMode='yellow_blink';await refresh();check(dot.style.backgroundColor==='#e7a52e'&&dot.attrs.title==='Blinking amber','Discovery dot indicates blinking amber');
current='connecting';ledMode='yellow';await refresh();check(dot.attrs.title==='Solid amber','Connecting dot is amber');
current='down';ledMode='off';await refresh();check(dot.style.backgroundColor==='transparent'&&dot.attrs.title==='Off','WAN down dot is dark');
current='online';ledMode='off';await refresh();check(dot.attrs.title==='Off','Blue disabled stays dark even when online');
ledMode='purple_blink';mode='test_purple_blink';remaining=10;await refresh();check(dot.attrs.title==='Blinking purple','Temporary test shows selected logical mode');
current='leds_off';await refresh();check(dot.attrs.title==='Off','Global LEDs off overrides stale mode');
current='inactive';await refresh();check(dot.attrs.title==='LED status unavailable','Inactive service does not claim LED ownership');
current='online';ledMode='unknown';await refresh();check(dot.attrs.title==='LED status unavailable','Unknown mode stays neutral');
current='online';ledMode='blue';await refresh();failStatus=true;await refresh();check(dot.style.backgroundColor==='transparent'&&dot.attrs.title==='LED status unavailable','Failed RPC clears stale color');
console.log(count+' mocked view checks passed');
})().catch(e=>{console.error(e);process.exit(1);});
