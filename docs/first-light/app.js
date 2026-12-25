'use strict';
const win=document.querySelector('#window'), overlay=document.querySelector('#overlay'), stage=document.querySelector('#stage'), proof=document.querySelector('.proof');
const live = document.querySelector('#announcement');
const restoreWindow = document.querySelector('#restore-window');
const art='assets/fujikageql.svg', parentArt='assets/fujikage.png';
const paths={
  next:'M9 5l7 7-7 7',back:'M15 5l-7 7 7 7',down:'M5 9l7 7 7-7', arrow:'M3 12h17m-6-6 6 6-6 6',up:'M5 19 19 5M7 5h12v12',
  photo:'M5 4h14q2 0 2 2v12q0 2-2 2H5q-2 0-2-2V6q0-2 2-2Zm-2 12 5-5 5 5 3-3 5 5M17 8.5a1.5 1.5 0 1 1-3 0 1.5 1.5 0 1 1 3 0Z',
  grid:'M5 3h4q1 0 1 1v5q0 1-1 1H4q-1 0-1-1V4q0-1 1-1Zm10 0h5q1 0 1 1v5q0 1-1 1h-5q-1 0-1-1V4q0-1 1-1ZM4 14h5q1 0 1 1v5q0 1-1 1H4q-1 0-1-1v-5q0-1 1-1Zm11 0h5q1 0 1 1v5q0 1-1 1h-5q-1 0-1-1v-5q0-1 1-1Z',
  folder:'M3 5q0-1 2-1h5l2 3h8q2 0 2 2v9q0 2-2 2H4q-2 0-2-2V6q0-1 1-1Zm0 4h18',
  moon:'M20.8 14A9 9 0 0 1 10 3.2 9 9 0 1 0 20.8 14Z',sun:'M17 12a5 5 0 1 1-10 0 5 5 0 1 1 10 0ZM12 2v2m0 16v2M2 12h2m16 0h2M5 5l1.5 1.5m11 11L19 19M5 19l1.5-1.5m11-11L19 5',
  reset:'M4 10a8 8 0 1 1 1 7M4 4v6h6',more:'M5 12h.2m6.7 0h.2m6.7 0h.2',info:'M22 12A10 10 0 1 1 2 12a10 10 0 1 1 20 0ZM12 11v6m-1-6h1m-1 6h2m-1-10h.01',
  caution:'M10.4 4a1.8 1.8 0 0 1 3.2 0l8 14a1.6 1.6 0 0 1-1.4 2.4H3.8A1.6 1.6 0 0 1 2.4 18ZM12 9v5m0 3h.01',confirm:'M22 12A10 10 0 1 1 2 12a10 10 0 1 1 20 0ZM7 12l3.5 3.5L17 9',x:'M5 5l14 14M19 5 5 19',plus:'M12 4v16M4 12h16',
  disk:'M3 12l2.5-7q.5-1 2-1h9q1.5 0 2 1l2.5 7M5 12h14q2 0 2 2v4q0 2-2 2H5q-2 0-2-2v-4q0-2 2-2Zm11 4h2',
  cloud:'M6 18a4 4 0 0 1-1-8 7 7 0 0 1 13-1 4.6 4.6 0 0 1 0 9Z',lock:'M7 10V7a5 5 0 0 1 10 0v3M6 10h12q2 0 2 2v7q0 2-2 2H6q-2 0-2-2v-7q0-2 2-2ZM12 15v2',
  network:'M21 12a9 9 0 1 1-18 0 9 9 0 1 1 18 0ZM3 12h18M12 3q8 9 0 18-8-9 0-18Z',
};
const ic=(name,size=18)=>`<svg aria-hidden="true" width="${size}" height="${size}" viewBox="0 0 24 24" stroke="currentColor" stroke-width="${name==='more'?3.5:1.75}" fill="none" stroke-linecap="round" stroke-linejoin="round"><path d="${paths[name]}"/></svg>`;
const btn=(name,go,style='',disabled=false)=>`<button class="btn ${style}" data-go="${go}" ${disabled?'disabled':''}>${name}</button>`;
const link=(name,go)=>`<button class="link" data-go="${go}">${name}</button>`;
const row=(icon,title,sub,go,badge='')=>`<button class="row" data-go="${go}">${ic(icon,21)}<span class="grow"><strong>${title}</strong>${sub?`<small>${sub}</small>`:''}</span>${badge?`<span class="badge">${badge}</span>`:''}${ic('next',14)}</button>`;
const pic=`<svg class="filepic" viewBox="0 0 66 79" aria-label="RAF document" role="img"><defs><linearGradient id="white" x2=".1" y2="1"><stop stop-color="white"/><stop offset="1" stop-color="#f9fafb"/></linearGradient><linearGradient id="fold" x2="1" y2="0"><stop stop-color="#b4bcc7"/><stop offset="1" stop-color="#f3f4f5"/></linearGradient></defs><path d="M8 1h33q3 0 5 2l15 15q2 2 2 6v48q0 6-6 6H8q-6 0-6-6V7q0-6 6-6" fill="url(#white)" stroke="#aeafba" stroke-width=".6"/><path d="M43 1v15q0 5 5 5h15Z" fill="url(#fold)"/><rect x="13" y="25" width="40" height="28" rx="3.5" fill="#b6c3d7"/><circle cx="40" cy="33" r="3.5" fill="#fff"/><path d="M13 46l11-12 12 12 7-6 10 9q0 4-3 4H16q-3 0-3-3" fill="#64748b"/><text x="33" y="69" text-anchor="middle" font-family="Helvetica,Arial,sans-serif" font-size="12.5" fill="#777980" letter-spacing=".3" font-weight="bold">RAF</text></svg>`;
const folderPic=`<svg class="folderpic" aria-hidden="true" viewBox="0 0 80 66"><defs><linearGradient id="front" x2="0" y2="1"><stop stop-color="#86d6fc"/><stop offset="1" stop-color="#43aef1"/></linearGradient></defs><path fill="#158ccc" d="M2 9q0-6 6-6h19q3 0 5 2l5 5h35q6 0 6 6v38q0 7-7 7H9q-7 0-7-7Z"/><rect x="5" y="14" width="70" height="35" rx="3" fill="#e4f4ff"/><rect x="1" y="17" width="78" height="46" rx="6" fill="url(#front)" stroke="#66b5e7" stroke-width=".5"/><path d="M6 18h68" stroke="#fff" stroke-opacity=".38"/></svg>`;
const volumes={
 local:{name:'Lake Kawaguchi',path:'/Users/demo/Pictures/Lake Kawaguchi',format:'APFS',icon:'folder'},
 network:{name:'Studio Archive',path:'/Volumes/Studio NAS/Studio Archive',format:'SMB',icon:'network',probe:true},
 external:{name:'Travel SSD',path:'/Volumes/Travel SSD',format:'exFAT',icon:'disk',companion:true},
 nfs:{name:'Contact Sheets',path:'/Volumes/Photo Server/Contact Sheets',format:'NFS',icon:'network',skip:true},
 cloud:{name:'Client Proofs',path:'/Users/demo/Cloud Drive/Client Proofs',format:'File Provider',icon:'cloud',skip:true},
 locked:{name:'Camera Card',path:'/Volumes/Camera Card',format:'Read-only',icon:'lock',locked:true},
};
const subfolders = ['Outtakes', 'Day 2', 'Day 3'];
let folders, selected, view, prev, worked, timer, job, expanded, excludeDraft, restoreFocus;
const confirmFinder = () => btn('I saw it in Finder', 'worked', 'primary');
const announce = message => { live.textContent = message; };
const current=()=>folders[selected];
const cloudRisk = 'Adding icons can download files or sync metadata across devices.';
const eligible=(f,remove=false)=>!f.locked&&!f.offline&&(remove||((!f.probe||f.tested)&&(!(f.skip||f.companion)||f.optIn)));
function save(id) {
 selected = id;
 folders[id] ??= { ...volumes[id], excluded: exclusions[id] ?? [], applied: 0, optIn: false, tested: false };
 sync(current());
}
function header(title,back='',right='about'){
 return `<header><div class="line"><div class="traffic"><button data-go="close" title="Close" aria-label="Close">×</button><button data-go="minimize" title="Minimize" aria-label="Minimize">−</button><span></span></div>${back?`<button class="ic back" aria-label="Back" data-go="${back}">${ic('back',20)}</button>`:''}</div><div class="title">${!back&&title==='FujikageQL'?`<img src="${art}" alt="">`:''}${title}</div>${right?`<button class="ic" data-go="${right}" title="About and help" aria-label="About and help"><span class="question">?</span></button>`:''}</header>`;
}
function demo(){return `<div class="demo"><div class="doc">${pic}<span>DSCF0218.RAF</span></div><div class="indicator"><button class="key" data-go="space" title="Replay the Quick Look illustration">Space</button>${ic('arrow',17)}</div><button class="preview" data-go="example" title="Show the sample photo" aria-label="Show sample photo"><span class="bar"><span>×</span><span>↗</span><b>DSCF0218.RAF</b></span><img src="assets/lake.webp" alt="Mount Fuji above a fishing boat at dawn"></button></div>`}
function home(success){
return header('FujikageQL')+`<div class="intro">${demo()}${success?`<h1>You can quit FujikageQL.</h1><p>Finder handles Quick Look from here. Open this app again to test a file or manage Finder icons.</p><div class="actions">${btn('Finder help…','help','large')}${btn('Quit','close','primary large')}</div>`:`<h1>Select a RAF in Finder and press Space.</h1><p>See the camera’s own JPEG with your film simulation, even for compressed RAFs.</p><div class="actions">${btn('No preview?','help','large')}${confirmFinder()}</div>`}</div>
<div class="shortcuts">${row('photo','Open a RAF…','Test a file here, independently of Finder.','openRAF')}${row('grid','Finder icons','Add thumbnails if the icon grid stays blank.','folders')}</div>`;
}
function help(){return header('Finder help','home')+`<section class="body"><h1>No preview when you press Space?</h1><p>macOS chooses which Quick Look extension Finder uses.</p><div class="group">
<div class="tip"><span class="num">1</span><div><b>Check Quick Look in System Settings.</b><p>In General → Login Items &amp; Extensions, look for Quick Look and turn on FujikageQL if it’s listed.</p><small>On some versions of macOS, search Settings for “Extensions”.</small><div>${btn('Open System Settings '+ic('up',13),'settings')}</div></div></div>
<div class="tip"><span class="num">2</span><div><b>Try the RAF in Finder again.</b><p>Close the preview, reselect the file, then press Space.</p></div></div>
<div class="tip"><span class="num">3</span><div><b>Still blank? Check the file here.</b><p>An in-app preview tests the embedded JPEG only.</p>${btn('Open a RAF…','openRAF')}</div></div></div>
<div class="foot">${link('Only the icons are blank','folders')}${confirmFinder()}</div></section>`}
function finderRetry() {
 return header('Finder help', 'image') + `<section class="body"><h1>Try DSCF0218.RAF in Finder</h1><p>The embedded JPEG opened here. In Finder, select the same RAF and press Space.</p>
 <div class="foot">${btn('Still Blank in Finder', 'finder-still-blank')}${confirmFinder()}</div></section>`;
}
function finderStillBlank() {
 return header('Finder help', 'finder-retry') + `<section class="body"><h1>Finder still shows no preview</h1><p>Check that FujikageQL is in Applications and enabled in System Settings. If it’s missing from the list, open the app from Applications once, then check again.</p>
 <div class="foot">${btn('Open Support…', 'support')}${btn('Check Setup Again', 'help', 'primary')}</div></section>`;
}
function imageScreen(){return header('DSCF0218.RAF',prev||'home')+`<img class="wide-image" src="assets/lake.webp" alt="Sample image of Mount Fuji"><div class="imagefoot"><div><strong>Embedded JPEG · Sample preview</strong><small>Finder still needs to be tested separately.</small></div><div class="inline-actions">${btn('Open Another…','openRAF')}${btn('Retry This RAF in Finder','finder-retry','primary')}</div></div>`}
function foldersScreen(){return header('Finder icons','home')+`<section class="body">
<h1>Blank icons in Finder?</h1><p>Thumbnails and Space previews work separately. Add custom icons to RAFs in a folder and its subfolders.</p>
${Object.keys(folders).length?`<div class="between"><b>Saved folders</b>${btn(ic('plus',14)+' Add Folder…','pick')}</div><div class="group">${Object.entries(folders).map(([k,f])=>row(f.icon,f.name,f.path+' · '+f.format,'folder-'+k,f.offline?'Access needed':f.locked?'Read-only':!eligible(f)?'Adding disabled':f.applied?f.applied+' applied':'Ready')).join('')}</div><small>Choose a folder to review exclusions, add icons or remove them.</small>`:`<div class="empty centered">${folderPic}<h2>Drop a folder here</h2><p>You’ll review it before anything changes.</p>${btn('Choose Folder…','pick','primary large')}</div><p class="small">Selected folders are remembered. Custom icons use Finder metadata. Your photos and existing icons stay intact.</p>`}
<div class="foot">${link('Why are icons separate?','why')}${btn('Done','home')}</div></section>`}
function warning(f){
 const check=(label,sub,field)=>`<label class="checkline"><input type="checkbox" data-field="${field}" ${f[field]?'checked':''}><span>${label}<small>${sub}</small></span></label>`;
 let title,body,extra='';
 if(f.offline){title='Folder access needed.';body='Select this folder again to restore access.';extra=btn('Reauthorize…','reauthorize')}
 else if(f.locked){title='This volume is read-only.';body='Choose a writable folder to add or remove icons.'}
 else if(f.probe&&!f.tested){title='Check this share first.';body='SMB support varies. Test how this share stores Finder metadata before adding any icons.';extra=btn('Review Test…','probe')}
 else if(f.companion){title='Companion files may appear.';body='This volume may store each custom icon in a separate ._ file beside the RAF. Adding icons requires your approval.';extra=check('Allow ._ files in '+f.name,'Applies only to this saved folder.','optIn')}
 else if (f.skip) {
   const nfs = f.format === 'NFS';
   title = nfs ? 'Try Finder first.' : 'This is a cloud folder.';
   body = nfs ? 'Finder may show thumbnails on NFS without custom icons.' : cloudRisk;
   const label = nfs ? 'Allow custom icons in ' : 'Allow downloads and metadata sync in ';
   extra = check(label + f.name, 'Also allows ._ companion files in this folder.', 'optIn');
 }
 else return '';
 return `<div class="message">${ic(f.locked?'lock':'caution',19)}<div><b>${title}</b><p>${body}</p>${extra}</div></div>`;
}
const heading=f=>`<div class="detail-main">${folderPic}<div class="grow"><h1>${f.name}</h1><div class="detail-path">${f.path} · ${f.format}${f.tested?' · Test complete':''}</div></div><button class="ic" data-go="manage" title="Manage folder" aria-label="Manage folder">${ic('more',17)}</button></div>`;
const item=(left,right)=>`<div class="lineitem"><span>${left}</span><span class="count">${right}</span></div>`;
function folderScreen(){
 const f = current(), canAdd = eligible(f), canRemove = eligible(f, true) && f.applied > 0;
 const hasPending = pendingFiles(f).length > 0;
 const hasFailures = retryableFiles(f).length > 0;
 const add = hasPending ? btn('Add Icons…', 'add', 'primary', !canAdd)
     : hasFailures ? btn('Retry Failed Files…', 'retry', 'primary', !canAdd)
     : btn('Add Icons…', 'add', 'primary', true);
 const status = !canAdd ? 'Adding disabled' : hasPending ? 'Ready to scan'
     : hasFailures ? 'Files failed' : 'No pending files';
 return header('Review folder','folders')+`<section class="body">${heading(f)}${warning(f)}
 <div class="group">${item('Include subfolders','Always')}${item('Excluded subfolders',link((f.excluded.length?f.excluded.map(i=>subfolders[i]).join(', '):'Choose…')+' '+ic('next',12),'exclude'))}
 ${item('Add icons', status)}${f.applied ? item('Icons added in scope', f.applied) : ''}</div>
 <p class="small">${canAdd ? 'Existing custom icons are skipped. Image data stays untouched.' : canRemove ? 'You can still remove icons FujikageQL applied.' : 'This folder is unavailable for adding or removing icons.'}</p>
 <div class="foot">${f.applied ? btn('Remove Icons…','remove','',!canRemove) : link('Forget Folder…','forget')}${add}</div>${f.lastResult ? `<div class="last-result">${link('View Last Result', 'show-result')}</div>` : ''}</section>`;
}
function stats(j){return `<div class="results group"><div><strong id="changed">${j.changed}</strong><small>${j.remove?'Removed':'Added'}</small></div><div><strong id="skipped">${j.skipped}</strong><small>Skipped</small></div><div><strong id="failed">${j.failed}</strong><small>Failed</small></div><div><strong id="left">${j.total-j.done}</strong><small>Remaining</small></div></div>`}
function progressScreen(finished) {
 const j = job;
 let title = j.remove ? 'Removing icons' : 'Adding icons';
 let explanation = 'Completed changes will be kept if you stop.';
 if (j.stopping) {
   title = 'Stopping…';
   explanation = 'Waiting for the current file to finish.';
 }
 if (finished) {
   title = j.stopped ? 'Stopped after ' + j.done + ' RAFs' : j.failed ? 'Finished with errors' : 'Finished';
   explanation = j.stopped ? 'Completed changes were kept. Remaining RAFs were untouched.'
       : j.remove ? 'Other custom icons were left alone.' : 'Existing custom icons were left alone.';
 }
 const note = finished && !j.remove && j.changed ? 'You can remove the added icons from the folder view.' : '';
 return header(current().name, '', '') + `<section class="body"><div class="progress-head">
 <h1>${title}</h1><p>${explanation}</p>
 <progress class="prog" id="progress" value="${j.done}" max="${j.total}" aria-label="${j.remove ? 'Removing Finder icons' : 'Adding Finder icons'}"></progress>
 <div class="between"><span id="status">${finished ? '' : 'Processing RAFs…'}</span><span id="counter">${j.done} of ${j.total}</span></div></div>${stats(j)}
 ${finished && j.issues.length ? `<button class="fold" data-go="details" aria-expanded="${expanded}" aria-controls="issues">${ic(expanded ? 'down' : 'next', 13)} Skipped files and errors</button>
 <div id="issues" class="group tinylist" ${expanded ? '' : 'hidden'}>${j.issues.map(([file, reason]) => item(file, reason)).join('')}</div>` : ''}
 <div class="foot"><small>${note}</small>${finished ? btn('Done', 'detail', 'primary') : btn('Stop', 'stop', '', j.stopping)}</div></section>`;
}
function brand() {
 const sizes = [64, 48, 32, 24, 16];
 const pairs = sizes.map(size => `<div class="dock-pair"><img src="${parentArt}" width="${size}" alt="Fujikage at ${size} points"><img src="${art}" width="${size}" alt="FujikageQL at ${size} points"></div>`).join('');
 return header('App icon', 'home', '') + `<div class="brandblock">
 <div class="brandpair"><figure><img src="${parentArt}" alt="Original sunset mountain"><figcaption>Fujikage</figcaption></figure>
 <figure><img src="${art}" alt="Sun rising behind the mountain"><figcaption>FujikageQL</figcaption></figure></div>
 <div class="dock">${pairs}</div><p>The same mountain at first light.</p></div>`;
}
function focusWindow(selector) {
 const target = (selector && win.querySelector(selector))
     || win.querySelector('h1') || win.querySelector('.title') || win.querySelector('button');
 if (target && !target.matches('button, input')) target.tabIndex = -1;
 target?.focus({ preventScroll: true });
}
function show(next, focusSelector) {
 closeSheet();
 proof.querySelector('[data-go=brand]').disabled = next === 'run';
 view = next === 'home' && worked ? 'worked' : next;
 const screens = {
   home: () => home(false), worked: () => home(true), help,
   'finder-retry': finderRetry, 'finder-still-blank': finderStillBlank,
   folders: foldersScreen, detail: folderScreen, image: imageScreen,
   run: () => progressScreen(false), result: () => progressScreen(true),
   brand, closed: () => btn('Open FujikageQL', 'home', 'large')
 };
 win.className = view;
 win.innerHTML = screens[view]();
 if (!win.hidden) focusWindow(focusSelector);
 proof.querySelector('#theme').innerHTML = ic(document.body.classList.contains('dark') ? 'sun' : 'moon', 16);
 proof.querySelector('#reset').innerHTML = ic('reset', 15);
}
function setMinimized(minimized) {
 win.hidden = minimized;
 restoreWindow.hidden = !minimized;
 if (minimized) restoreWindow.focus();
 else focusWindow();
}
function sheet(id,title,content,controls=btn('Done','dismiss','primary')){
 if(overlay.hidden)restoreFocus=document.activeElement;
 overlay.dataset.dialog=id;overlay.hidden=false;stage.inert=true;proof.inert=true;
 overlay.innerHTML=`<div class="sheet" role="dialog" aria-modal="true" aria-labelledby="sheetTitle"><h2 id="sheetTitle">${title}</h2>${content}<div class="foot">${controls}</div></div>`;
 overlay.querySelector('button:not(:disabled),input')?.focus({preventScroll:true});
}
function closeSheet(){if(!overlay.hidden){overlay.hidden=true;overlay.innerHTML='';delete overlay.dataset.dialog;stage.inert=false;proof.inert=false;restoreFocus?.focus?.({preventScroll:true})}}
const cancel=()=>btn('Cancel','dismiss');
function ask(remove, retry = false) {
 const f = current();
 if (!eligible(f, remove)) return;
 const candidates = remove ? fileIDs(f).filter(id => disk[selected].has(id))
     : retry ? retryableFiles(f) : pendingFiles(f);
 if (!candidates.length) return;

 const title = remove ? `Remove icons from ${f.name}?`
     : retry ? `Retry failed files in ${f.name}?` : `Add icons in ${f.name}?`;
 const body = remove ? 'Remove icons that FujikageQL applied and that are still in place.'
     : retry ? 'Retry files that encountered temporary errors. Existing custom icons are skipped.'
     : 'Scan this folder and its included subfolders. Add Finder icons where there’s no custom icon.';
 const cloud = !remove && f.optIn && f.format === 'File Provider' ? cloudRisk + ' ' : '';
 const companion = remove && (f.probe || f.companion || f.skip)
     ? 'Removal can update ._ companion files. Other metadata is preserved.'
     : !remove && f.optIn ? 'This folder allows ._ companion files.' : '';
 sheet('confirm', title, `<p>${body} Image data stays untouched.</p>
 <p class="tiny folder-path">${f.path}</p>
 ${f.excluded.length ? `<p class="tiny">Excluded: ${f.excluded.map(i => subfolders[i]).join(', ')}</p>` : ''}
 ${companion ? `<p class="tiny warn">${cloud}${companion}</p>` : ''}`,
 cancel() + btn(remove ? 'Remove Icons' : retry ? 'Retry Failed Files' : 'Add Icons',
     remove ? 'doRemove' : retry ? 'doRetry' : 'doAdd', remove ? 'redfill' : 'primary'));
}
function commands(go){
 const f=current();
 if(go.startsWith('folder-')){save(go.slice(7));return show('detail')}
 if(view==='run'&&go==='brand')return; if (go === 'help') worked = false;
 if (['home', 'detail', 'help', 'folders', 'brand', 'image', 'finder-retry', 'finder-still-blank'].includes(go)) return show(go);
 switch(go){
 case 'close': if(view==='run'){if(job.stopping)break;sheet('stop','Stop before closing?',`<p>Completed changes will be kept. You can review the results before closing.</p>`,btn('Keep Going','dismiss')+btn('Stop and Review','stop','primary'));break}show('closed');break;
 case 'minimize': setMinimized(true); break;
 case 'restore-window': setMinimized(false); break;
 case 'support': sheet('support', 'FujikageQL Support', `<p>Look for setup help under Support in the project. If Finder still fails, note your macOS version and whether FujikageQL appeared in System Settings.</p><p class="tiny">This offline proof simulates opening support.</p>`); break;
 case 'reauthorize': sheet('reauthorize', 'Select ' + f.name, `<p>Choose the same folder to restore access.</p><p class="tiny folder-path">${f.path}</p>`, cancel() + btn('Select Folder', 'restore-access', 'primary')); break;
 case 'restore-access': f.offline = false; show('detail'); announce('Folder access restored.'); break;
 case 'show-result': job = f.lastResult; expanded = false; show('result'); break;
 case 'reset': reset();break;
 case 'dismiss':closeSheet();break;
 case 'theme':document.body.classList.toggle('dark');document.querySelector('#theme').innerHTML=ic(document.body.classList.contains('dark')?'sun':'moon',16);break;
 case 'worked':worked=true;show('worked');break;
 case 'space':{
   const preview=win.querySelector('.preview'), key=win.querySelector('.key');preview.classList.add('closed');key.classList.add('pressed');
   setTimeout(()=>{preview.classList.remove('closed');key.classList.remove('pressed')},360);break}
 case 'example':prev=view;show('image');break;
 case 'about': sheet('about','FujikageQL',`<p>Free and open source. Previews are read locally from your RAFs. No image data is rewritten.</p><div class="group">${row('info','Finder help','Check the Quick Look extension.','help')}${row('up','Support and source code','Find setup help or report an issue.','support')}<button class="row" data-go="parent"><img src="${parentArt}" width="31" style="border-radius:7px" alt=""><span class="grow"><strong>Meet Fujikage</strong><small>Control your camera from iPad or iPhone.</small></span>${ic('up',15)}</button></div>`);break;
 case 'parent': sheet('parent','Fujikage',`<p>In the Mac app, this opens the Fujikage product page. This proof stays offline.</p>`);break;
 case 'settings':sheet('settings','System Settings',`<p>The app would open macOS System Settings here. This proof can’t change settings or check which provider Finder chose.</p>`);break;
 case 'why': sheet('why','Finder chooses two providers',`<p>Space previews and grid thumbnails use separate extensions. On local APFS or HFS+ disks, Finder has sometimes chosen Apple’s RAW thumbnailer even when the preview works.</p><p style="margin-top:10px">On NFS, Finder has requested FujikageQL thumbnails directly. Behavior on SMB is unverified. Check the grid first.</p>`);break;
 case 'openRAF': if(view!=='image')prev=view;sheet('openRAF','Open a RAF',`<p>Choose a sample to simulate the Mac file picker. Nothing will be read from your disk.</p><div class="group">${row('photo','DSCF0218.RAF','Compressed RAF · Embedded JPEG available','sample')}${row('photo','DSCF0220.RAF','Unreadable embedded JPEG','broken')}</div>`,cancel());break;
 case 'sample':show('image');break;
 case 'broken':sheet('broken','No readable preview in DSCF0220.RAF',`<p>FujikageQL couldn’t read an embedded JPEG. Try another RAF to check whether this is specific to the file.</p>`,btn('Close','dismiss')+btn('Try Another…','openRAF','primary'));break;
 case 'pick':sheet('pick','Choose a folder',`<p>Sample folders simulate access through the Mac folder picker. No files will be opened or changed.</p><div class="group">${Object.entries(volumes).map(([id,v])=>row(v.icon,v.name,v.path+' · '+v.format,'folder-'+id,folders[id]?'Saved':'')).join('')}</div>`,cancel());break;
 case 'exclude':excludeDraft=[...f.excluded];sheet('exclude','Exclude subfolders',`<p>Skip the selected subfolders and everything inside them when adding or removing icons.</p><div class="group">${subfolders.map((name,i)=>`<label class="checkline"><input type="checkbox" data-exclude="${i}" ${f.excluded.includes(i)?'checked':''}><span class="grow">${name}</span></label>`).join('')}</div>`,cancel()+btn('Save','saveExclusions','primary'));break;
 case 'saveExclusions':f.excluded = excludeDraft.sort(); exclusions[selected] = f.excluded; sync(f); show('detail');break;
 case 'manage':sheet('manage',f.name,`<p>Forgetting this folder leaves all existing icons in place.</p><div class="group">${row('folder','Excluded subfolders',f.excluded.length+' excluded','exclude')}${f.applied&&eligible(f,true)?row('reset','Remove Icons…','Only icons added by FujikageQL in scope.','remove'):''}${row('x','Forget Folder…','Remove saved access and folder preferences.','forget')}</div>`);break;
 case 'forget':sheet('forget','Forget '+f.name+'?',`<p>Saved access and folder preferences will be cleared. Exclusions and Finder icons stay in place. To manage them again, select the folder again.</p>`,cancel()+btn('Forget Folder','doForget','redfill'));break;
 case 'doForget':delete folders[selected];selected=null;show('folders');break;
 case 'probe':sheet('probe','Test metadata on Studio Archive?',`<p>The app would create a temporary test file in this folder, try Finder metadata, then remove the test file. A ._ companion may appear during this test. No RAFs are changed.</p><p class="tiny">The proof simulates a share that requires companion files.</p>`,cancel()+btn('Run Test','doProbe','primary'));break;
 case 'doProbe':f.tested=true;f.companion=true;show('detail');break;
 case 'add':ask(false);break;
 case 'remove':ask(true);break;
 case 'retry': ask(false, true); break;
 case 'doAdd': case 'doRemove': case 'doRetry': begin(go === 'doRemove', go === 'doRetry'); break;
 case 'stop': stopJob(); break;
 case 'details': expanded = !expanded; show('result', '[data-go=details]'); break;
 }
}
let disk, outcomes, exclusions;
function fileIDs(f) {
 return Array.from({ length: 144 }, (_, index) => index + 1)
     .filter(id => !f.excluded.includes(subfolderIndex(id)));
}
function subfolderIndex(id) {
 return id <= 18 ? 0 : id <= 45 ? 1 : id <= 57 ? 2 : -1;
}
function filePath(id) {
 const subfolder = subfolders[subfolderIndex(id)];
 const name = 'DSCF' + String(217 + id).padStart(4, '0') + '.RAF';
 return subfolder ? subfolder + '/' + name : name;
}
function sync(f) {
 disk[selected] ??= new Set();
 outcomes[selected] ??= new Map();
 f.applied = fileIDs(f).filter(id => disk[selected].has(id)).length;
}
function pendingFiles(f) {
 return fileIDs(f).filter(id => !disk[selected].has(id) && !outcomes[selected].has(id));
}
function retryableFiles(f) {
 return fileIDs(f).filter(id => outcomes[selected].get(id) === 'retry');
}
function begin(remove = false, retry = false, shortcut = false) {
 const f = current();
 if (!eligible(f, remove)) return;
 const ids = remove ? fileIDs(f).filter(id => disk[selected].has(id))
     : retry ? retryableFiles(f) : pendingFiles(f);
 if (!ids.length) return;

 expanded = false;
 job = { remove, retry, total: ids.length, changed: 0, skipped: 0, failed: 0, issues: [], done: 0, ids };
 show('run');
 announce(remove ? 'Removing Finder icons.' : retry ? 'Retrying failed files.' : 'Adding Finder icons.');
 if (shortcut) {
   advance(64);
   finish(true);
   return;
 }
 timer = setInterval(() => {
   advance(2);
   if (job.done >= job.total) finish();
 }, 170);
}
function advance(count) {
 const j = job;
 for (let index = 0; index < count && j.done < j.total; index++) {
   const id = j.ids[j.done++];
   if (j.remove) {
     disk[selected].delete(id);
     j.changed++;
   } else if (id % 17 === 0) {
     j.skipped++;
     outcomes[selected].set(id, 'skipped');
     j.issues.push([filePath(id), 'Existing custom icon']);
   } else if (id % 41 === 0 && !j.retry) {
     j.failed++;
     outcomes[selected].set(id, 'retry');
     j.issues.push([filePath(id), 'Temporary read error']);
   } else {
     j.changed++;
     disk[selected].add(id);
     outcomes[selected].delete(id);
   }
 }
 const get = id => document.getElementById(id);
 get('progress').value = j.done;
 get('counter').textContent = j.done + ' of ' + j.total;
 get('status').textContent = filePath(j.ids[j.done - 1]);
 for (const key of ['changed', 'failed', 'skipped']) get(key).textContent = j[key];
 get('left').textContent = j.total - j.done;
 if (j.done % 20 === 0 && j.done < j.total) announce(j.done + ' of ' + j.total + ' RAFs checked.');
}
function stopJob() {
 if (view !== 'run' || job.stopping) return;
 clearInterval(timer);
 job.stopping = true;
 show('run');
 announce('Stopping.');
 timer = setTimeout(() => finish(true), 250);
}
function finish(stopped = false) {
 clearInterval(timer);
 job.stopping = false;
 job.stopped = stopped;
 current().lastResult = job;
 sync(current());
 const closing = overlay.dataset.dialog === 'stop';
 show('result');
 const action = job.remove ? ' removed' : ' added';
 announce((stopped ? 'Stopped. ' : 'Finished. ') + job.changed + action + ', ' + job.skipped + ' skipped, ' + job.failed + ' failed.');
 if (closing) {
   sheet('closed-result', 'The job has finished', '<p>Review the results or close the window.</p>',
       btn('Review Results', 'dismiss', 'primary') + btn('Close Window', 'close'));
 }
}
function reset(next = 'home') {
 clearInterval(timer);
 if (win.hidden) setMinimized(false);
 folders = {}; disk = {}; outcomes = {}; exclusions = {};
 selected = null; worked = false; prev = 'home'; job = null; expanded = false;
 announce('');
 if (['local', 'network', 'external', 'offline', 'run', 'result'].includes(next)) {
   save(next === 'offline' || next === 'run' || next === 'result' ? 'local' : next);
   if (next === 'run' || next === 'result') { begin(false, false, next === 'result'); return; }
   if (next === 'offline') current().offline = true;
   next = 'detail';
 }
 if (next === 'worked') worked = true;
 show(next);
}
document.addEventListener('click',e=>{
 const el=e.target.closest('[data-go]');
 if(el){commands(el.dataset.go);return}
 if(e.target===overlay)closeSheet();
});
document.addEventListener('change',e=>{
 if(e.target.id==='jump'){const next=e.target.value;e.target.selectedIndex=0;reset(next);return}
 if(e.target.dataset.field){current()[e.target.dataset.field]=e.target.checked;show('detail', '[data-field=optIn]');return}
 if(e.target.dataset.exclude!==undefined){const n=Number(e.target.dataset.exclude);if(e.target.checked)excludeDraft.push(n);else excludeDraft=excludeDraft.filter(i=>i!==n)}
});
document.addEventListener('keydown',e=>{
 if(e.key==='Escape'){if(!overlay.hidden)closeSheet();else if(!win.hidden && ['help','folders','image','brand','detail','finder-retry','finder-still-blank'].includes(view))commands(win.querySelector('.back').dataset.go);return}
 if(!overlay.hidden&&e.key==='Tab'){const items=[...overlay.querySelectorAll('input,button:not(:disabled)')],a=items[0],z=items[items.length-1];if(e.shiftKey&&document.activeElement===a){e.preventDefault();z.focus()}else if(!e.shiftKey&&document.activeElement===z){e.preventDefault();a.focus()}return}
 const illustrationFocused = e.target === document.body || e.target.matches?.('#window h1');
 if (overlay.hidden && !win.hidden && e.code === 'Space' && ['home', 'worked'].includes(view) && illustrationFocused) {
   e.preventDefault();
   if (!e.repeat) commands('space');
 }
});
document.addEventListener('dragover',e=>{e.preventDefault();if(['home','worked','folders'].includes(view)&&overlay.hidden&&!win.hidden)win.classList.add('drag')});
document.addEventListener('dragleave',e=>{if(!e.relatedTarget)win.classList.remove('drag')});
document.addEventListener('drop',e=>{e.preventDefault();win.classList.remove('drag');if(overlay.hidden&&!win.hidden&&['home','worked','folders'].includes(view))commands(view==='folders'?'pick':'openRAF')});
if(matchMedia('(prefers-color-scheme: dark)').matches)document.body.classList.add('dark');
reset();
