import {canonical,record,newId,purged,day,stamp,parseDate,shiftData,hashValue,hashRaw,validateDeep,from64,to64,included} from './protocol.mjs';
import {readState,mutate,makeBackup,readBackup,pinHash} from './storage.mjs';
import {connect,disconnect,sync,syncStatus,listDevices,revokeDevice,renameDevice} from './sync.mjs';
import {SYNC_INTERVALS,interval,intervalLabel,shouldPoll,WIDGETS,selectWidgets} from './runtime-policy.mjs';
const main=document.querySelector('#main'), nav=document.querySelector('#nav'), dialog=document.querySelector('#dialog'), content=document.querySelector('#dialog-content'), toast=document.querySelector('#toast'), lockBtn=document.querySelector('#lock');
const MODULES=[
 ['event','Kalendarz','▦'],['task','Zadania','✓'],['note','Notatki','▤'],['budget','Budżet','▰'],['payment','Płatności','▣'],['work_shift','Grafik pracy','◷'],['reminder','Przypomnienia','◴'],['shopping','Zakupy','🛒'],['favorite','Zakładki','☆'],['journal','Dziennik','▥'],['contact','Kontakty','♙'],['study','Studia','◇'],['vehicle','Pojazdy','◉'],['travel','Podróże','✈'],['budget_plan','Stałe opłaty','↻'],['budget_goal','Oszczędności','◎'],['mail','E-mail','✉'],['ai','Asystent AI','✦']
];
const MODULE=Object.fromEntries(MODULES.map(x=>[x[0],x]));
const txt=(k,l,t='text',opts=[])=>({k,l,t,opts});
const body=txt('body','Notatka','memo'), date=txt('date','Termin','datetime'), optional=txt('date','Termin (opcjonalny)','datetime?'), alert=txt('alert','Przypomnienie','bool'), lead=txt('lead','Wyprzedzenie (min)','int'), repeat=txt('repeat','Powtarzanie','select',['Nie','Codziennie','Co tydzień','Co miesiąc','Co rok']);
const choice=(k,l,...opts)=>txt(k,l,'select',opts);
const amount=txt('amount','Kwota (PLN)','money');
const FIELDS={
 event:[date,txt('end','Koniec','datetime?'),txt('category','Kategoria'),txt('place','Miejsce'),alert,lead,repeat,body],
 reminder:[date,alert,lead,repeat,body],
 task:[optional,choice('priority','Priorytet','Normalny','Wysoki','Niski'),choice('status','Status','Do zrobienia','W trakcie','Gotowe'),alert,lead,txt('checklist','Podzadania','memo'),body],
 note:[txt('category','Folder'),txt('pinned','Przypięta','bool'),body],
 journal:[txt('journal_date','Data dziennika','day'),body],
 shopping:[txt('category','Nazwa listy'),txt('quantity','Ilość'),txt('unit_price','Cena jednostkowa','money?'),choice('status','Status','Do kupienia','Gotowe'),body],
 payment:[date,amount,choice('category','Rodzaj','Rachunek','Subskrypcja','Rata','Inne'),choice('status','Status','Do zapłaty','Opłacone'),alert,lead,body],
 budget:[date,choice('flow','Rodzaj','Wydatek','Przychód'),amount,txt('category','Kategoria'),choice('status','Status','Do zapłaty','Opłacone','Do zatwierdzenia','Zatwierdzona'),alert,lead,body],
 favorite:[txt('target','Adres strony','url'),txt('category','Grupa'),body],
 contact:[txt('phone','Telefon'),txt('email','E-mail'),txt('birthday','Urodziny','day?'),txt('address','Adres'),body],
 study:[txt('category','Rodzaj'),txt('subject','Przedmiot'),txt('place','Miejsce'),txt('target','Link'),optional,choice('status','Status','Planowane','W trakcie','Gotowe'),alert,lead,repeat,body],
 vehicle:[txt('category','Rodzaj'),txt('vehicle_name','Pojazd'),txt('registration','Numer rejestracyjny'),txt('mileage','Przebieg (km)'),txt('amount','Koszt','money?'),optional,choice('status','Status','Planowane','W trakcie','Gotowe'),alert,lead,body],
 travel:[txt('category','Rodzaj'),txt('destination','Kierunek'),txt('place','Miejsce'),txt('target','Link'),optional,txt('end','Powrót','datetime?'),txt('amount','Koszt','money?'),txt('checklist','Plan','memo'),choice('status','Status','Planowane','W trakcie','Gotowe'),alert,lead,body],
 work_shift:[txt('work_day','Dzień','day'),choice('shift_type','Rodzaj','Praca','Wolne','Urlop','L4'),txt('start','Od','time'),txt('finish','Do','time'),alert,lead,body]
};
const links={mail:{Gmail:'https://mail.google.com',Outlook:'https://outlook.live.com','WP Poczta':'https://poczta.wp.pl','Onet Poczta':'https://poczta.onet.pl','Interia':'https://poczta.interia.pl'},ai:{ChatGPT:'https://chatgpt.com',Gemini:'https://gemini.google.com',Claude:'https://claude.ai',Copilot:'https://copilot.microsoft.com',Perplexity:'https://www.perplexity.ai/'}};
let state,page='home',activeKind=null,locked=false,busy=false,status='Lokalnie · offline',noticeTimer,query='',updatedWorker=null,reloadOnControllerChange=false,blobURLs=[];
function el(tag,props={},...kids){const n=document.createElement(tag);for(const [k,v] of Object.entries(props)){if(k==='class')n.className=v;else if(k==='text')n.textContent=v;else if(k.startsWith('on'))n.addEventListener(k.slice(2),v);else if(k==='checked'||k==='disabled'||k==='hidden')n[k]=v;else if(v!=null)n.setAttribute(k,String(v));}for(const child of kids.flat())if(child!=null)n.append(child.nodeType?child:document.createTextNode(String(child)));return n;}
const t=(tag,text,cls)=>el(tag,{text,class:cls||''});
const btn=(text,action,cls='',disabled=false)=>el('button',{type:'button',class:cls,onclick:action,disabled},text);
const row=(...kids)=>el('div',{class:'row wrap'},kids);
const card=(...kids)=>el('section',{class:'card'},kids);
const empty=text=>t('p',text,'empty');
const money=n=>new Intl.NumberFormat('pl-PL',{style:'currency',currency:'PLN'}).format(Number(n)||0);
const done=v=>['Gotowe','Opłacone','Zatwierdzona'].includes(v.data.status);
const moduleEnabled=k=>state.prefs.modules===null||state.prefs.modules.includes(k);
const records=()=>Object.entries(state.records).map(([id,r])=>({id,raw:r.payload,v:JSON.parse(r.payload)})).filter(x=>!purged(x.v));
const visible=()=>records().filter(x=>!x.v.deleted&&moduleEnabled(x.v.kind));
function say(text){clearTimeout(noticeTimer);toast.textContent=text;toast.hidden=false;noticeTimer=setTimeout(()=>toast.hidden=true,4200);}
async function refresh(renderNow=true){state=await readState();if(renderNow)render();}
function route(target,kind=null){if(locked)return;page=target;activeKind=kind;query='';render();window.scrollTo(0,0);}
function modal(title,...children){content.replaceChildren(el('div',{class:'row between'},t('h2',title),btn('Zamknij',()=>dialog.close(),'ghost')), ...children);if(!dialog.open)dialog.showModal();}
function clearURLs(){for(const url of blobURLs)URL.revokeObjectURL(url);blobURLs=[];}
dialog.addEventListener('close',clearURLs);
function setStatus(s){status=s;document.querySelector('#connection').textContent=locked?'Zablokowana':s;}
async function act(job){if(busy)return;busy=true;try{await job();}catch(e){say(e.message||'Operacja nie powiodła się.');}finally{busy=false;}}
let pollTimer=null,pushTimer=null,lastHomeRefresh=0;
function stopPolling(){clearInterval(pollTimer);clearTimeout(pushTimer);pollTimer=null;pushTimer=null;}
function startPolling(){
 if(pollTimer!==null||locked||document.hidden)return;
 pollTimer=setInterval(()=>{
   if(!state||locked||document.hidden){stopPolling();return;}
   void syncNow();
   if(page==='home'&&!dialog.open&&Date.now()-lastHomeRefresh>=60000){lastHomeRefresh=Date.now();void refresh();}
 },15000);
}
function queuePush(){
 clearTimeout(pushTimer);
 if(state?.prefs.autoSync===false||state?.prefs.syncImmediate===false||locked||document.hidden)return;
 pushTimer=setTimeout(()=>{pushTimer=null;void syncNow(false,true);},1500);
}
async function saved(message='Zapisano'){await refresh();say(message);queuePush();}
function entry(x){const v=x.v,d=v.data,fav=state.prefs.favorites.includes(x.id);const extra=[d.date||d.work_day||d.next||d.journal_date||'',d.status||'',d.amount!=null?(state.prefs.privacy?'••••':money(d.amount)):''].filter(Boolean).join(' · ');
 return el('button',{class:'entry',type:'button',onclick:()=>detail(x.id)},t('span',MODULE[v.kind]?.[2]||'▤','e-icon'),el('div',{class:'grow'},t('strong',(fav?'★ ':'')+d.title),t('small',extra||MODULE[v.kind]?.[1]||v.kind)),t('span','›','muted'));
}
function list(xs,label='Brak wpisów.'){return xs.length?el('div',{class:'list'},xs.map(entry)):empty(label);}
function tiles(){let mods=MODULES.filter(([k])=>moduleEnabled(k));mods.sort((a,b)=>Number(state.prefs.favorites.includes(b[0]))-Number(state.prefs.favorites.includes(a[0])));return el('div',{class:'grid'},mods.map(([k,label,icon])=>el('button',{class:'tile',type:'button',onclick:()=>route('module',k)},t('span',icon,'glyph'),t('span',(state.prefs.favorites.includes(k)?'★ ':'')+label))));}
function due(x){const d=x.v.data;if(done(x.v)||d.alert!==true||d.notified===true)return null;return parseDate(d.snooze)||((parseDate(d.date))?new Date(+parseDate(d.date)-(Number(d.lead)||0)*60000):null);}
function home(){const xs=visible(),now=new Date(),date=new Intl.DateTimeFormat('pl-PL',{weekday:'long',day:'numeric',month:'long',year:'numeric'}).format(now),shift=xs.find(x=>x.v.kind==='work_shift'&&x.v.data.work_day===day(now));
 const upcoming=xs.filter(x=>!done(x.v)&&parseDate(x.v.data.date)&&+parseDate(x.v.data.date)>=Date.now()-86400000).sort((a,b)=>a.v.data.date.localeCompare(b.v.data.date)).slice(0,5);
 const alarms=xs.filter(x=>due(x)&&+due(x)<=Date.now());
 main.append(t('h1','Dzień dobry!'),t('p',status,'muted'),el('section',{class:'hero'},t('small',date),t('h2',shift?.v.data.title||'Twój dzień'),t('p',xs.filter(x=>x.v.kind==='task'&&!done(x.v)).length+' zadań do wykonania · '+xs.filter(x=>x.v.kind==='event'&&x.v.data.date?.startsWith(day(now))).length+' wydarzeń dzisiaj')));
 if(updatedWorker)main.append(card(t('h3','Dostępna aktualizacja PWA'),btn('Zaktualizuj aplikację',()=>{reloadOnControllerChange=true;updatedWorker.postMessage('ACTIVATE_UPDATE');},'primary')));
 if(state.prefs.dashboardWidgets)main.append(t('h2','Moje widżety'),widgetPreview());
 if(alarms.length)main.append(t('h2','Przypomnienia wymagające uwagi'),list(alarms));
 main.append(t('h2','Najbliższe terminy'),list(upcoming,'Nie masz najbliższych terminów.'));
 const fav=xs.filter(x=>state.prefs.favorites.includes(x.id));if(fav.length)main.append(t('h2','Ulubione'),list(fav));
 main.append(t('h2','Szybki dostęp'),tiles());
}
function modulePage(k){const mod=MODULE[k];main.append(el('div',{class:'row between'},t('h1',mod[1]),btn(state.prefs.favorites.includes(k)?'★':'☆',()=>act(async()=>{await mutate(s=>{const f=s.prefs.favorites;s.prefs.favorites=f.includes(k)?f.filter(x=>x!==k):[...f,k];});await refresh();}))));
 if(k==='ai'){aiPage();return;}
 if(k==='mail'){
   if(state.prefs.privacy){main.append(card(t('p','Poczta ukryta w trybie prywatności.')));return;}
   main.append(card(t('p','Otwórz swoją pocztę na oficjalnej stronie lub utwórz wiadomość w systemowym kliencie. PWA nie łączy się bezpośrednio z IMAP/SMTP i nie przechowuje haseł.'),
     el('p',{},el('a',{href:'mailto:',class:'primary'},'+ Nowa wiadomość w kliencie systemowym')),
     t('p','Wymaga skonfigurowanej aplikacji pocztowej; wysłanie zatwierdzasz w niej.','muted'),
     Object.entries(links.mail).map(([label,url])=>el('p',{},el('a',{href:url,target:'_blank',rel:'noopener noreferrer'},label)))));return;
 }

 const xs=visible().filter(x=>x.v.kind===k).sort((a,b)=>String(a.v.data.date||a.v.data.next||'').localeCompare(String(b.v.data.date||b.v.data.next||'')));
 if(FIELDS[k])main.append(btn('+ Dodaj wpis',()=>edit(k),'primary full'));
 else main.append(card(t('p','Podgląd zsynchronizowanych danych. Reguły opłat i cele oszczędnościowe edytuj w natywnej aplikacji lub na komputerze. PWA nie nalicza cyklicznych opłat.','muted')));
 if(k==='budget'){const month=day(new Date()).slice(0,7);const balance=xs.filter(x=>done(x.v)&&x.v.data.date?.startsWith(month)).reduce((a,x)=>a+(x.v.data.flow==='Przychód'?1:-1)*Number(x.v.data.amount||0),0);main.append(card(t('small','Bilans bieżącego miesiąca'),t('p',state.prefs.privacy?'••••':money(balance),'metric')));}
 main.append(t('h2','Wpisy'),list(xs));
}
function addPage(){main.append(t('h1','Dodaj wpis'),el('div',{class:'grid'},MODULES.filter(([k])=>FIELDS[k]&&moduleEnabled(k)).map(([k,label,glyph])=>el('button',{class:'tile',onclick:()=>edit(k)},t('span',glyph,'glyph'),label))));}
function searchPage(){main.append(t('h1','Szukaj'));const input=el('input',{type:'search',placeholder:'Wpisz szukaną frazę',value:query,'aria-label':'Szukaj wpisów'});const result=el('div',{class:'list'});function filter(){query=input.value;const q=query.trim().toLocaleLowerCase('pl');result.replaceChildren(q?list(visible().filter(x=>JSON.stringify(x.v.data).toLocaleLowerCase('pl').includes(q)),'Brak wyników.'):empty('Wpisz nazwę lub słowo.'));}input.addEventListener('input',filter);main.append(card(input),result);filter();}
function fieldUI(f,data){const existing=data[f.k];let control;
 if(f.t==='bool')control=el('input',{type:'checkbox',checked:existing===true,name:f.k});
 else if(f.t==='select'){const opts=[...new Set([...f.opts,...(typeof existing==='string'&&existing?[existing]:[])])];control=el('select',{name:f.k},opts.map(s=>el('option',{value:s},s)));control.value=existing??opts[0];}
 else if(f.t==='memo'){control=el('textarea',{name:f.k},existing??'');}
 else {const kind=f.t.startsWith('datetime')?'datetime-local':f.t.startsWith('day')?'date':f.t==='time'?'time':'text';
  let value=existing??(f.t==='datetime'?stamp(new Date()):f.t==='day'?day(new Date()):f.k==='start'?'06:00':f.k==='finish'?'14:00':f.t==='int'?0:'');if(kind==='datetime-local')value=String(value).replace(' ','T');
  control=el('input',{name:f.k,type:kind,value:String(value),required:f.t==='datetime'||f.t==='day'||f.k==='title'?'required':null,inputmode:f.t.startsWith('money')?'decimal':f.t==='int'?'numeric':null,maxlength:kind==='text'?10000:null});
 }
 return el('label',{class:f.t==='bool'?'checkbox':''},f.t==='bool'?control:f.l,f.t==='bool'?f.l:control);
}
function getData(fields,form,old){const d={...(old?.data||{})};for(const f of fields){const input=form.elements.namedItem(f.k);let value=f.t==='bool'?input.checked:input.value.trim();
  if(f.t.startsWith('datetime')){value=value.replace('T',' ');if((f.t==='datetime'||value)&&!parseDate(value))throw Error('Niepoprawny termin: '+f.l);}
  if(f.t.startsWith('money')){if(!value&&f.t.endsWith('?'))value=null;else{value=Number(value.replace(',','.'));if(!Number.isFinite(value)||value<0||value>1e8)throw Error('Podaj poprawną kwotę.');value=Math.round(value*100)/100;}}
  if(f.t==='int'){value=Number(value);if(!Number.isInteger(value)||value<0||value>525600)throw Error('Niepoprawne wyprzedzenie.');}
  d[f.k]=value;
 }return d;}
function edit(k,id=null){
 const old=id?JSON.parse(state.records[id].payload):null, before=id?state.records[id].payload:null, data=old?.data||{alert:['event','reminder','payment'].includes(k)};
 const fields=[...(k==='work_shift'?[]:[txt('title','Nazwa')]),...FIELDS[k]];
 const form=el('form',{},fields.map(f=>fieldUI(f,data)));
 form.append(el('button',{type:'submit',class:'primary full'},'Zapisz wpis'));
 form.addEventListener('submit',ev=>{ev.preventDefault();act(async()=>{
  let d=getData(fields,form,old),rid=id||newId();
  if(k!=='work_shift'&&!d.title)throw Error('Podaj nazwę.');
  if(k==='work_shift'){rid=await hashValue(['work_shift',d.work_day]);if(id&&rid!==id)throw Error('Aby zmienić dzień, utwórz nowy wpis.');d=shiftData(d.work_day,d.shift_type,d.start,d.finish,d.alert,d.lead,d.body);}
  else if(d.alert&&!parseDate(d.date))throw Error('Wybierz termin przypomnienia.');
  if(parseDate(d.end)&&parseDate(d.date)&&parseDate(d.end)<parseDate(d.date))throw Error('Koniec nie może poprzedzać początku.');
  if(k==='favorite'||(['study','travel'].includes(k)&&d.target)){if(!/^https?:\/\//i.test(d.target||''))throw Error('Podaj adres http:// lub https://.');}
  if(k==='budget'){d.manual??=true;const settled=['Opłacone','Zatwierdzona'].includes(d.status);d.status=d.flow==='Przychód'?(settled?'Zatwierdzona':'Do zatwierdzenia'):(settled?'Opłacone':'Do zapłaty');}
  if(k==='payment'){d.flow='Wydatek';d.repeat??='Nie';d.manual??=true;}
  if(k==='note'&&old?.data.body!==d.body)delete d.body_html;
  if(['date','lead','alert'].some(f=>d[f]!==old?.data[f])){delete d.notified;delete d.snooze;}
  const val=record(k,d,old);await validateDeep(rid,val,true);const raw=canonical(val);
  await mutate(s=>{const prev=s.records[rid];if((prev?.payload??null)!==before)throw Error('Wpis został zmieniony w innym oknie. Otwórz go ponownie.');s.records[rid]={payload:raw,base:prev?.base||''};});dialog.close();await saved();route('module',k);
 });});
 modal(old?'Edytuj wpis':'Dodaj · '+MODULE[k][1],...(old?.data.body_html?[t('p','Zmiana tekstu usuwa formatowanie HTML z notatki.','muted')]:[]),form);
}
async function changeEntry(id,before,transform){await mutate(s=>{const r=s.records[id];if(!r||r.payload!==before)throw Error('Wpis zmienił się. Otwórz ponownie.');r.payload=canonical(transform(JSON.parse(r.payload)));});await saved();}
async function attach(id,file){if(!file||file.size>32*1024*1024||!file.type.startsWith('image/'))throw Error('Wybierz zdjęcie do 32 MB.');let image,objectURL=URL.createObjectURL(file);try{image=new Image();image.src=objectURL;await image.decode();if(image.width*image.height>50e6)throw Error('Za duże zdjęcie.');const canvas=document.createElement('canvas'),scale=Math.min(1,1600/Math.max(image.width,image.height));canvas.width=Math.max(1,Math.round(image.width*scale));canvas.height=Math.max(1,Math.round(image.height*scale));const ctx=canvas.getContext('2d');ctx.fillStyle='white';ctx.fillRect(0,0,canvas.width,canvas.height);ctx.drawImage(image,0,0,canvas.width,canvas.height);const blob=await new Promise(r=>canvas.toBlob(r,'image/jpeg',.84));if(!blob||blob.size>8*1024*1024)throw Error('Zdjęcie jest za duże.');await mutate(s=>{if(!s.records[id]||JSON.parse(s.records[id].payload).deleted)throw Error('Wpis jest niedostępny.');s.photos[newId()]={record_id:id,blob};});await saved('Dodano lokalne zdjęcie.');detail(id);}finally{URL.revokeObjectURL(objectURL);}}
function detail(id){clearURLs();const r=state.records[id];if(!r)return;const v=JSON.parse(r.payload),d=v.data;if(purged(v))return;
 const blocks=[t('p',MODULE[v.kind]?.[1]||v.kind,'muted')];
 for(const [k,label] of [['date','Termin'],['end','Koniec'],['category','Kategoria'],['status','Status'],['quantity','Ilość'],['amount','Kwota'],['phone','Telefon'],['email','E-mail'],['next','Następny termin'],['work_day','Dzień'],['body','Notatka'],['checklist','Lista']])if(d[k]!=null&&d[k]!=='')blocks.push(el('div',{class:'card'},t('small',label),t('p',k==='amount'?(state.prefs.privacy?'••••':money(d[k])):String(d[k]),'note-text')));
 if(typeof d.target==='string'&&/^https?:\/\//i.test(d.target))blocks.push(el('a',{href:d.target,target:'_blank',rel:'noopener noreferrer'},'Otwórz stronę'));
 if(!v.deleted){
  blocks.push(row(FIELDS[v.kind]?btn('Edytuj',()=>edit(v.kind,id),'primary'):null,btn(state.prefs.favorites.includes(id)?'Usuń z ulubionych':'Dodaj do ulubionych',()=>act(async()=>{await mutate(s=>{const f=s.prefs.favorites;s.prefs.favorites=f.includes(id)?f.filter(x=>x!==id):[...f,id];});await refresh();detail(id);})),['task','shopping','payment','budget'].includes(v.kind)?btn(done(v)?'Cofnij wykonanie':'Oznacz jako gotowe',()=>act(async()=>{await changeEntry(id,r.payload,val=>{const d=val.data,was=done(val);d.status=val.kind==='budget'?(d.flow==='Przychód'?(was?'Do zatwierdzenia':'Zatwierdzona'):(was?'Do zapłaty':'Opłacone')):val.kind==='payment'?(was?'Do zapłaty':'Opłacone'):val.kind==='shopping'?(was?'Do kupienia':'Gotowe'):(was?'Do zrobienia':'Gotowe');return val;});detail(id);})):null));
  if(d.alert===true&&!done(v))blocks.push(row(btn('Odłóż o 15 min',()=>act(async()=>{await changeEntry(id,r.payload,val=>{val.data.snooze=stamp(new Date(Date.now()+900000));val.data.notified=false;return val;});detail(id);})),btn('Oznacz przypomnienie jako przeczytane',()=>act(async()=>{await changeEntry(id,r.payload,val=>{val.data.notified=true;delete val.data.snooze;return val;});detail(id);}))));
  const photos=Object.entries(state.photos).filter(([,p])=>p.record_id===id);
  blocks.push(t('h3','Zdjęcia na tym urządzeniu'));
  for(const [pid,p] of photos){const url=URL.createObjectURL(p.blob);blobURLs.push(url);blocks.push(el('img',{src:url,class:'photo',alt:'Zdjęcie do wpisu'}),btn('Usuń zdjęcie',()=>act(async()=>{if(!confirm('Usunąć lokalne zdjęcie?'))return;await mutate(s=>delete s.photos[pid]);await saved();detail(id);}),'danger-btn'));}
  const file=el('input',{type:'file',accept:'image/*',onchange:()=>act(()=>attach(id,file.files[0]))});blocks.push(el('label',{},'Dodaj zdjęcie z aparatu lub galerii',file));
  blocks.push(btn('Przenieś do kosza',()=>act(async()=>{if(!confirm('Przenieść wpis do kosza?'))return;await changeEntry(id,r.payload,val=>({...val,deleted:true}));dialog.close();}),'danger-btn'));
 }else blocks.push(btn('Przywróć',()=>act(async()=>{await changeEntry(id,r.payload,val=>({...val,deleted:false}));dialog.close();}),'primary'));
 // Keep object URLs created above valid through modal replacement.
 modal(d.title,...blocks);
}
function settings(){main.append(t('h1','Ustawienia'),card(t('h3','Wygląd i prywatność'),
 el('label',{},'Motyw',(()=>{const s=el('select',{},['system','light','dark'].map((v,i)=>el('option',{value:v},['Systemowy','Jasny','Ciemny'][i])));s.value=state.prefs.theme;s.onchange=()=>act(async()=>{await mutate(x=>x.prefs.theme=s.value);await refresh();});return s;})()),
 prefCheck('privacy','Ukryj kwoty w podsumowaniach'),
 btn(state.prefs.pin?'Zmień lub usuń PIN':'Ustaw PIN',pinSettings),t('p','PIN blokuje interfejs. Nie szyfruje lokalnej bazy i nie zastępuje blokady telefonu.','muted')),
 card(t('h3','Moduły na tym urządzeniu'),MODULES.map(([k,label])=>{const checkbox=el('input',{type:'checkbox',checked:moduleEnabled(k),onchange:()=>act(async()=>{await mutate(s=>{const current=s.prefs.modules??MODULES.map(x=>x[0]);s.prefs.modules=checkbox.checked?[...new Set([...current,k])]:current.filter(i=>i!==k);});await refresh();})});return el('label',{class:'checkbox'},checkbox,label);})),
 card(t('h3','Synchronizacja PC ↔ telefon'),t('p',status,'muted'),t('p','Dane szyfrowane przed wysłaniem. Hasło i tokeny tylko w pamięci bieżącej sesji; po zamknięciu zaloguj się ponownie. Skonfiguruj najpierw Windows.','muted'),
 syncStatus().connected?row(btn('Synchronizuj teraz',()=>syncNow(true),'primary'),btn('Rozłącz',()=>act(async()=>{disconnect();setStatus('Lokalnie · offline');await refresh();}))):btn('Połącz z Firebase',syncSettings,'primary'),
 syncStatus().connected?btn('Moje urządzenia',()=>act(showDevices)):null,
 t('p',syncStatus().connected?syncStatus().registryStatus:'','muted'),prefCheck('autoSync','Automatyczna synchronizacja podczas pracy',true),syncIntervalControl(),prefCheck('syncImmediate','Wysyłaj zaraz po zapisie',true),btn('Konflikty: '+Object.keys(state.conflicts).length,conflicts)),
 card(t('h3','Widżety'),btn('Ustawienia widżetów',widgetSettings),t('p','Podgląd na pulpicie aplikacji.','muted')),
 card(t('h3','Diagnostyka'),btn('Sprawdź dane i synchronizację',()=>act(()=>diagnostics(false)))),
 card(t('h3','Kopie zapasowe'),t('p','Szyfrowany eksport .pab. Zdjęcia lokalne w kopii. Regularnie zapisuj kopię w Plikach.','muted'),row(btn('Eksportuj',()=>backupDialog(false),'primary'),btn('Przywróć',()=>backupDialog(true))),btn('Kosz',()=>modal('Kosz',list(records().filter(x=>x.v.deleted),'Kosz jest pusty.')))),
 card(t('h3','Instalacja i aktualizacje'),t('p','iPhone: otwórz w Safari → Udostępnij → Do ekranu początkowego. Nie wymaga podpisu ani odnawiania.','muted'),btn('Sprawdź aktualizację PWA',checkUpdate),t('p','Wersja 0.7.0 PWA · widżety i przypomnienia wewnątrz aplikacji, bez systemowych widżetów i OCR.','muted')));
}
function prefCheck(k,label,defaultValue=false){const c=el('input',{type:'checkbox',checked:state.prefs[k]??defaultValue,onchange:()=>act(async()=>{await mutate(s=>s.prefs[k]=c.checked);await refresh();})});return el('label',{class:'checkbox'},c,label);}
function pinSettings(){const f=el('form'),old=el('input',{type:'password',inputmode:'numeric',autocomplete:'off'}),pin=el('input',{type:'password',inputmode:'numeric',autocomplete:'new-password'}),again=el('input',{type:'password',inputmode:'numeric',autocomplete:'new-password'});
 if(state.prefs.pin)f.append(el('label',{},'Obecny PIN',old));f.append(el('label',{},'Nowy PIN (4–12 cyfr, puste = usuń)',pin),el('label',{},'Powtórz PIN',again),el('button',{type:'submit',class:'primary full'},'Zapisz'));
 f.onsubmit=e=>{e.preventDefault();act(async()=>{const current=state.prefs.pin;if(current&&await pinHash(old.value,from64(current.salt))!==current.hash)throw Error('Nieprawidłowy PIN.');if(pin.value!==again.value||pin.value&&!/^\d{4,12}$/.test(pin.value))throw Error('Wpisz zgodny PIN: 4–12 cyfr.');let next=null;if(pin.value){const salt=crypto.getRandomValues(new Uint8Array(16));next={salt:to64(salt),hash:await pinHash(pin.value,salt),failures:0,until:0};}await mutate(s=>{if(canonical(s.prefs.pin)!==canonical(current))throw Error('PIN zmienił się.');s.prefs.pin=next;});dialog.close();await saved();});};modal('Zabezpieczenia',f);
}
function lockScreen(){const pin=el('input',{type:'password',inputmode:'numeric',autocomplete:'off',required:true,placeholder:'PIN'});const f=el('form',{},el('label',{},'Kod PIN',pin),el('button',{type:'submit',class:'primary full'},'Odblokuj'));
 f.onsubmit=e=>{e.preventDefault();act(async()=>{const current=(await readState()).prefs.pin;if(!current){locked=false;await refresh();startPolling();return;}if(Date.now()<current.until)throw Error('Poczekaj chwilę przed kolejną próbą.');const ok=await pinHash(pin.value,from64(current.salt))===current.hash;await mutate(s=>{if(s.prefs.pin?.hash!==current.hash)throw Error('Kod PIN zmienił się.');s.prefs.pin.failures=ok?0:(current.failures||0)+1;s.prefs.pin.until=!ok&&s.prefs.pin.failures>=5?Date.now()+30000:0;});if(!ok)throw Error('Nieprawidłowy PIN.');locked=false;await refresh();startPolling();void syncNow();});};
 main.append(el('section',{class:'locked'},el('img',{src:'assets/icon-192.png',alt:''}),t('h1','Personal Assistant'),t('p','Odblokuj aplikację','muted'),f));}
function lock(){if(!state?.prefs.pin)return;locked=true;stopPolling();if(dialog.open)dialog.close();render();}
function syncSettings(){const f=el('form'),inputs={};for(const [k,label,type] of [['project','Project ID','text'],['key','Web API Key','text'],['email','E-mail Firebase','email'],['password','Hasło Firebase','password'],['encryption','Wspólne hasło szyfrowania','password']]){inputs[k]=el('input',{type,required:true,autocomplete:'off'});f.append(el('label',{},label,inputs[k]));}f.append(el('button',{type:'submit',class:'primary full'},'Połącz'));f.onsubmit=e=>{e.preventDefault();act(async()=>{setStatus('Łączenie…');try{await connect(inputs.project.value,inputs.key.value,inputs.email.value,inputs.password.value,inputs.encryption.value);dialog.close();setStatus('Połączono');await refresh();await syncNow(true);}catch(e){setStatus('Nie połączono · lokalnie');throw e;}finally{inputs.password.value='';inputs.encryption.value='';}});};modal('Synchronizacja z Windows',t('p','Użyj dokładnie tego samego projektu i konta Firebase oraz hasła szyfrowania. Nie wysyłaj ich w czacie.','muted'),f);}
async function syncNow(force=false,localChange=false){
 const info=syncStatus();
 if(!state||document.hidden||locked||(!force&&!navigator.onLine)||!shouldPoll({connected:info.connected,busy:info.busy,automatic:state.prefs.autoSync!==false,force,localChange,immediate:state.prefs.syncImmediate!==false,now:Date.now(),lastAttempt:info.lastAttempt,retry:info.retry,seconds:state.prefs.syncInterval}))return;
 try{
  if(force)setStatus('Synchronizowanie…');
  const result=await sync(force,localChange);
  if(result){setStatus(result.message);if(result.changed||force)await refresh(!dialog.open&&page!=='search'&&!(page==='module'&&activeKind==='ai'));}
 }catch(e){setStatus(syncStatus().connected?'Nie zsynchronizowano · dane lokalne':'Odłączono · dane lokalne');if(force||!syncStatus().connected)say(e.message||'Błąd połączenia.');if(!syncStatus().connected||syncStatus().lastChanged)await refresh(!dialog.open&&page!=='search'&&!(page==='module'&&activeKind==='ai'));}
}
function syncIntervalControl(){
 const ctrl=el('select',{'aria-label':'Interwał synchronizacji'},SYNC_INTERVALS.map(n=>el('option',{value:n},intervalLabel(n))));
 ctrl.value=String(interval(state.prefs.syncInterval));
 ctrl.addEventListener('change',()=>act(async()=>{await mutate(s=>s.prefs.syncInterval=interval(Number(ctrl.value)));await refresh();}));
 return el('label',{},'Sprawdzanie zmian',ctrl);
}
function widgetPreview(){
 const xs=visible(),now=new Date(),date=day(now),month=date.slice(0,7),rows=state.prefs.widgetRows===2?2:4;
 const reminders=xs.filter(x=>due(x)).sort((a,b)=>+due(a)-+due(b)),overdue=reminders.filter(x=>+due(x)<=Date.now()).length;
 const upcoming=xs.filter(x=>!done(x.v)&&parseDate(x.v.data.date)&&+parseDate(x.v.data.date)>=Date.now()-86400000).sort((a,b)=>a.v.data.date.localeCompare(b.v.data.date));
 const balance=xs.filter(x=>['budget','payment'].includes(x.v.kind)&&done(x.v)&&x.v.data.date?.startsWith(month)).reduce((a,x)=>a+(x.v.data.flow==='Przychód'?1:-1)*Number(x.v.data.amount||0),0);
 const tasks=xs.filter(x=>x.v.kind==='task'&&!done(x.v));
 const shifts=xs.filter(x=>x.v.kind==='work_shift'&&x.v.data.work_day===date);
 const data={
  agenda:upcoming.map(x=>x.v.data.title+' · '+x.v.data.date),
  tasks:tasks.map(x=>x.v.data.title),
  shift:shifts.map(x=>x.v.data.title),
  shopping:xs.filter(x=>x.v.kind==='shopping'&&!done(x.v)).map(x=>x.v.data.title),
  budget:[money(balance),'Bilans zatwierdzonych wpisów'],
  reminders:reminders.map(x=>x.v.data.title+' · '+stamp(due(x))),
  today:['Wydarzenia: '+xs.filter(x=>x.v.kind==='event'&&x.v.data.date?.startsWith(date)).length,'Zadania: '+tasks.length,'Przypomnienia: '+overdue]
 };
 const hide=state.prefs.privacy||!!state.prefs.pin||state.prefs.widgetPrivate!==false;
 const keys=selectWidgets(state.prefs.widgetKinds),availability={tasks:'task',shift:'work_shift',shopping:'shopping',budget:'budget'};
 return el('div',{},keys.length?keys.map(k=>card(t('h3',WIDGETS[k]),...(availability[k]&&!moduleEnabled(availability[k])?[t('p','Moduł wyłączony','muted')]:hide?[t('p','Podgląd chroniony','muted')]:data[k].length?data[k].slice(0,rows).map(line=>t('p',line)): [t('p','Brak wpisów','muted')]))):empty('Nie wybrano widżetów.'));
}
function widgetSettings(){
 const selected=selectWidgets(state.prefs.widgetKinds),controls=[];
 const save=async(fn)=>{await mutate(fn);await refresh(false);if(dialog.open)widgetSettings();if(page==='home')render();};
 for(const [key,label] of Object.entries(WIDGETS)){
  const input=el('input',{type:'checkbox',checked:selected.includes(key),onchange:()=>act(()=>save(s=>{const set=new Set(selectWidgets(s.prefs.widgetKinds));if(input.checked)set.add(key);else set.delete(key);s.prefs.widgetKinds=Object.keys(WIDGETS).filter(k=>set.has(k));}))});
  controls.push(el('label',{class:'checkbox'},input,label));
 }
 const check=(key,label,fallback)=>{const input=el('input',{type:'checkbox',checked:state.prefs[key]??fallback,onchange:()=>act(()=>save(s=>s.prefs[key]=input.checked))});return el('label',{class:'checkbox'},input,label);};
 const rows=el('select',{'aria-label':'Liczba wierszy'},el('option',{value:2},'2 — kompaktowo'),el('option',{value:4},'4 — szczegółowo'));rows.value=String(state.prefs.widgetRows===2?2:4);rows.onchange=()=>act(()=>save(s=>s.prefs.widgetRows=Number(rows.value)));
 modal('Widżety',card(check('dashboardWidgets','Pokaż na pulpicie',false),check('widgetPrivate','Ukryj dane w widżetach',true),...controls,el('label',{},'Liczba wierszy',rows)),t('h3','Podgląd'),widgetPreview(),t('p','Widżety PWA działają w aplikacji, a nie na systemowym ekranie głównym. PIN i tryb prywatności wymuszają ukrycie treści.','muted'));
}
async function diagnostics(verify){
 const snap=await readState(),info=syncStatus(),counts={pending:0,excluded:0};let invalid=0;
 for(const [id,r] of Object.entries(snap.records)){
  try{
   const value=JSON.parse(r.payload);
   if(included(value)){if(await hashRaw(r.payload)!==(r.base||''))counts.pending++;}else counts.excluded++;
   if(verify)await validateDeep(id,value,true);
  }catch{invalid++;}
 }
 if(locked)return;
 const time=x=>x?new Date(x).toLocaleString('pl-PL'):'Brak w tej sesji';
 const local=verify?(invalid?'Problemy w danych: '+invalid:'Struktura wpisów OK'):'Nie sprawdzono struktury';
 const lines=['Personal Assistant PWA 0.7.0','Połączenie: '+(info.connected?'skonfigurowane':'lokalne'),'Sieć (sygnał przeglądarki): '+(navigator.onLine?'dostępna':'offline'),'Automat: '+(snap.prefs.autoSync!==false?intervalLabel(snap.prefs.syncInterval):'wyłączony'),'Natychmiast po zapisie: '+(snap.prefs.syncImmediate!==false?'tak':'nie'),'Ostatni wynik: '+info.lastOutcome,'Ostatni cykl: '+time(info.lastSuccess),'Czas cyklu: '+(info.lastDuration??'—')+' ms','Ponowna próba: '+time(info.retry),'Oczekujące: '+counts.pending+'; konflikty: '+Object.keys(snap.conflicts).length+'; lokalne: '+counts.excluded,'Liczba rekordów: '+Object.keys(snap.records).length+'; zdjęć: '+Object.keys(snap.photos).length,'Weryfikacja: '+local];
 const display=snap.prefs.privacy?lines.filter(s=>!s.startsWith('Oczekujące')&&!s.startsWith('Liczba rekordów')):lines;
 modal('Diagnostyka',card(...display.map(s=>t('p',s))),row(btn('Odśwież',()=>act(()=>diagnostics(false))),btn('Sprawdź strukturę danych',()=>act(()=>diagnostics(true)))),btn('Kopiuj raport',()=>act(async()=>{if(state.prefs.privacy||locked)return;await navigator.clipboard.writeText(lines.join('\n'));say('Skopiowano raport bez danych logowania i treści wpisów.');}),'',!!snap.prefs.privacy),t('p','PWA nie ma systemowych przypomnień i widżetów. Test struktury tylko odczytuje dane; nie naprawia ani nie usuwa wpisów.','muted'));
}
async function showDevices(){
 if(locked||state.prefs.privacy){say('Wyłącz tryb prywatności, aby zobaczyć urządzenia.');return;}
 let items;try{items=await listDevices();}catch(e){if(!syncStatus().connected){setStatus('Odłączono · dane lokalne');await refresh();}throw e;}if(locked||state.prefs.privacy)return;
 const info=syncStatus();
 const input=el('input',{type:'text',value:info.deviceName,maxlength:80,'aria-label':'Nazwa tego urządzenia'});
 modal('Moje urządzenia',card(t('p',info.registryStatus,'muted'),el('label',{},'Nazwa tego urządzenia',input),btn('Zapisz nazwę',()=>act(async()=>{await renameDevice(input.value);await showDevices();}))),
 ...items.map(d=>card(t('h3',d.name+(d.id===info.deviceId?' (to urządzenie)':'')),t('p',d.platform+' • '+d.version+' • '+(d.revoked?'Odłączone':Date.now()-Date.parse(d.last_seen)>=-60000&&Date.now()-Date.parse(d.last_seen)<600000?'Ostatnio aktywne':'Brak niedawnej aktywności'),'muted'),t('p','Ostatnia aktywność: '+new Date(d.last_seen).toLocaleString('pl-PL')),d.id!==info.deviceId&&!d.revoked?btn('Odłącz',()=>act(async()=>{if(!confirm('Odłączyć '+d.name+'? Dane lokalne pozostaną. Urządzenie zatrzyma synchronizację przy następnym sprawdzeniu.'))return;await revokeDevice(d.id);await showDevices();}),'danger-btn'):null)),
 t('p','To rejestr ostatniej aktywności, nie status online. Starsze wersje nie są widoczne. Odłączenie nie unieważnia wspólnego konta Firebase.','muted'));
}
let aiDraft='';
function aiPage(){
 if(state.prefs.privacy){main.append(empty('Moduł AI ukryty w trybie prywatności.'));return;}
 const provider=el('select',{'aria-label':'Wybierz asystenta'},Object.keys(links.ai).map(name=>el('option',{value:name},name)));
 provider.value=links.ai[state.prefs.aiProvider]?state.prefs.aiProvider:'ChatGPT';
 const link=el('a',{href:links.ai[provider.value],target:'_blank',rel:'noopener noreferrer',class:'primary'},'Otwórz '+provider.value);
 provider.addEventListener('change',()=>{link.href=links.ai[provider.value];link.textContent='Otwórz '+provider.value;void mutate(s=>s.prefs.aiProvider=provider.value);});
 const prompt=el('textarea',{maxlength:10000,placeholder:'Wpisz polecenie…','aria-label':'Polecenie AI'},aiDraft);
 prompt.addEventListener('input',()=>{aiDraft=prompt.value;});
 const presets={'Zaplanuj dzień':'Pomóż mi zaplanować dzień. Moje priorytety: ','Podsumuj':'Streść poniższy tekst: ','Lista zadań':'Przygotuj listę zadań: ','Wiadomość':'Pomóż mi napisać wiadomość: '};
 main.append(card(t('h3','Wybierz asystenta'),provider,link,t('p','Otwiera oficjalną stronę. Nie zapisujemy hasła ani historii rozmów. Dostawca i przeglądarka mogą zachowywać sesję.','muted')),card(t('h3','Przygotuj polecenie'),el('div',{class:'row'},Object.entries(presets).map(([label,txt])=>btn(label,()=>{prompt.value=aiDraft=txt;}))),prompt,row(btn('Kopiuj',()=>act(async()=>{if(!prompt.value.trim())return;await navigator.clipboard.writeText(prompt.value);say('Skopiowano. Wklej tekst samodzielnie u dostawcy.');})),btn('Wyczyść',()=>{prompt.value=aiDraft='';})),t('p','Polecenie nie jest zapisywane ani wysyłane automatycznie.','muted')));
}
function conflicts(){
 const rows=Object.entries(state.conflicts).map(([id,c])=>{
   const actions=['local','cloud'].map((choice,i)=>btn(i?'Zachowaj chmurę':'Zachowaj telefon',()=>act(async()=>{
     await mutate(s=>{if(!s.conflicts[id]||canonical(s.conflicts[id])!==canonical(c))throw Error('Konflikt zmienił się.');s.conflicts[id].choice=choice;});
     dialog.close();await refresh();await syncNow(true);
   })));
   return card(t('h3',JSON.parse(c.local||c.cloud||'{}').data?.title||id),t('small','Telefon'),t('p',c.local||'Brak','note-text'),t('small','Chmura'),t('p',c.cloud||'Brak','note-text'),row(...actions));
 });
 modal('Konflikty',...(rows.length?rows:[empty('Brak konfliktów.')]));
}
function backupDialog(importing){const f=el('form'),password=el('input',{type:'password',required:true,minlength:12,autocomplete:'off'}),file=el('input',{type:'file',accept:'.pab,application/json',required:importing});if(importing)f.append(el('label',{},'Plik .pab',file));f.append(el('label',{},'Hasło kopii (minimum 12 znaków)',password),el('button',{type:'submit',class:'primary full'},importing?'Przywróć dane':'Zapisz kopię'));
 f.onsubmit=e=>{e.preventDefault();act(async()=>{if(importing){if(syncStatus().busy)throw Error('Poczekaj na synchronizację.');const data=await readBackup(file.files[0],password.value);if(!confirm('Zastąpić wszystkie lokalne wpisy i zdjęcia? Najpierw zapisz kopię obecnych danych.'))return;disconnect();await mutate(s=>{s.records=data.records;s.photos=data.photos;s.conflicts={};s.prefs.binding=data.binding;});setStatus('Lokalnie · offline');dialog.close();await saved('Przywrócono kopię.');}
 else{const value=await makeBackup(await readState(),password.value),url=URL.createObjectURL(new Blob([value],{type:'application/json'}));const a=el('a',{href:url,download:'PersonalAssistant_'+day(new Date())+'.pab'},'Pobierz zaszyfrowaną kopię');content.append(card(a,t('p','Zapisz plik w aplikacji Pliki.','muted')));blobURLs.push(url);password.value='';}});};modal(importing?'Przywróć kopię':'Eksportuj kopię',f);}
function render(){if(locked||state.prefs.privacy||page!=='module'||activeKind!=='ai')aiDraft='';document.documentElement.dataset.theme=state.prefs.theme;document.querySelector('#connection').textContent=locked?'Zablokowana':status;nav.hidden=locked;lockBtn.hidden=locked||!state.prefs.pin;main.replaceChildren();if(locked){lockScreen();return;}for(const b of nav.querySelectorAll('button'))b.classList.toggle('active',b.dataset.page===(page==='module'?'modules':page));
 if(page==='home')home();else if(page==='modules')main.append(t('h1','Moduły'),tiles());else if(page==='module')modulePage(activeKind);else if(page==='add')addPage();else if(page==='search')searchPage();else settings();}
let reg;
async function checkUpdate(){try{if(!reg)throw Error('Aktualizacje wymagają uruchomienia przez HTTPS.');await reg.update();if(reg.waiting){updatedWorker=reg.waiting;showUpdate();say('Nowa wersja gotowa do wczytania.');}else say('Sprawdzono aktualizację.');}catch(e){say(e.message||'Brak połączenia.');}}
function showUpdate(){if(!updatedWorker||locked)return;if(!dialog.open)render();say('Dostępna nowa wersja. Przejdź do Pulpitu.');}
async function registerSW(){if(!('serviceWorker'in navigator))return;try{reg=await navigator.serviceWorker.register('./sw.js');if(reg.waiting&&navigator.serviceWorker.controller){updatedWorker=reg.waiting;showUpdate();}reg.addEventListener('updatefound',()=>{const w=reg.installing;w?.addEventListener('statechange',()=>{if(w.state==='installed'&&navigator.serviceWorker.controller){updatedWorker=w;showUpdate();}});});navigator.serviceWorker.addEventListener('controllerchange',()=>{if(reloadOnControllerChange)location.reload();});}catch{say('Nie udało się przygotować trybu offline.');}}
for(const b of nav.querySelectorAll('button'))b.addEventListener('click',()=>route(b.dataset.page));lockBtn.addEventListener('click',lock);
document.addEventListener('visibilitychange',()=>{if(document.hidden){stopPolling();if(state?.prefs.pin)lock();}else{void refresh(!dialog.open);startPolling();void syncNow();if(navigator.onLine)reg?.update().catch(()=>{});}});window.addEventListener('online',()=>{void syncNow();});
try{state=await readState();locked=!!state.prefs.pin;render();startPolling();void registerSW();}catch{main.replaceChildren(t('h1','Nie udało się otworzyć bazy'),t('p','Otwórz aplikację przez HTTPS i nie usuwaj danych przeglądarki.'));}
