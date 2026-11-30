// SPDX-License-Identifier: Apache-2.0
#pragma once

static const char page_html[] = R"html(<!doctype html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Odin</title>
<style>
:root{color-scheme:light dark}
body{font:16px/1.4 system-ui,sans-serif;max-width:34rem;margin:1.5rem auto;padding:0 1rem}
h1{font-size:1.3rem}h2{font-size:1.05rem;margin-top:1.6rem}
table{border-collapse:collapse;width:100%}
td{padding:.25rem .5rem .25rem 0;border-bottom:1px solid #8884}
td:first-child{opacity:.7;width:45%}
button{font:inherit;padding:.4rem .9rem;margin:.6rem .4rem 0 0}
progress{width:100%;margin-top:.6rem}
#msg{margin-top:.6rem;min-height:1.4em}
</style></head><body>
<h1>Odin flight controller</h1>
<table id="st"></table>
<h2>Update</h2>
<input type="file" id="f" accept=".swu">
<div><button id="up">Install</button><button id="rb">Reboot</button></div>
<progress id="pr" max="1" value="0" hidden></progress>
<div id="msg"></div>
<script>
const $=id=>document.getElementById(id);
const msg=t=>$('msg').textContent=t;
async function status(){
  try{
    const s=await (await fetch('/api/status')).json();
    const rows=[['Version',s.version],['Running slot',s.slot],['Boot order',s.boot_order],
      ['Attempts left A / B',s.attempts_a+' / '+s.attempts_b],['Real-time core',s.core],
      ['Board time (UTC)',new Date(s.time*1000).toISOString().slice(0,19).replace('T',' ')],['Uptime',s.uptime+' s'],['Free memory',Math.round(s.mem_free_kb/1024)+' of '+Math.round(s.mem_total_kb/1024)+' MB']];
    $('st').replaceChildren(...rows.map(r=>{const tr=document.createElement('tr');
      r.forEach(c=>{const td=document.createElement('td');td.textContent=c;tr.append(td)});return tr}));
  }catch(e){}
}
$('up').onclick=()=>{
  const file=$('f').files[0]; if(!file){msg('Choose an update file first.');return}
  const x=new XMLHttpRequest(); x.open('POST','/api/update');
  x.setRequestHeader('Content-Type','application/octet-stream');
  $('pr').hidden=false;
  x.upload.onprogress=e=>{$('pr').value=e.loaded/e.total;msg('Uploading and installing…')};
  x.onload=()=>{$('pr').hidden=true;try{msg(JSON.parse(x.responseText).message)}catch(e){msg('Error '+x.status)}status()};
  x.onerror=()=>{$('pr').hidden=true;msg('Connection lost.')};
  x.send(file);
};
$('rb').onclick=async()=>{
  const r=await fetch('/api/reboot',{method:'POST'}); msg((await r.json()).message);
};
fetch('/api/time',{method:'POST',body:String(Math.floor(Date.now()/1000))}).catch(()=>{}).then(status);
setInterval(status,5000);
</script></body></html>
)html";
