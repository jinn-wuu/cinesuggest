/* CineSuggest shared helpers.
   Movies, users, likes and ratings come from the MySQL database through api/boot.php, which every page loads before this file. */

/* Make the hidden attribute always win over button styles (otherwise hidden buttons would still show). */
(function(){const s=document.createElement('style');s.textContent='[hidden]{display:none!important}';document.head.appendChild(s);})();

/* If api/boot.php did not run as PHP (for example the page was opened as a plain file), show a clear message instead of a blank site. */
if(typeof BOOT==='undefined'){window.M=[];window.RT={};window.BOOT={user:null,likes:[],ratings:{},posters:{},trailers:{},error:'nophp'};}

const em=n=>M.find(m=>m[0]===n||m[0].startsWith(n))?.[6]||'🎬';
const esc=t=>String(t).replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));

/* Posters: the picture of a movie is movies.poster_url in the database (set from Admin -> Movies -> Edit, or by tools/fetch-posters.php).
   When there is none, a designed poster is drawn automatically (genPoster below). */
const POSTER=BOOT.posters||{};
const slug=n=>n.toLowerCase().replace(/[^a-z0-9]+/g,'-').replace(/^-|-$/g,'');
/* Designed poster for ANY movie. It is used when a movie has no picture, and it is drawn from the movie's own data
   (title, year, genre, rating, emoji, colour), so a movie added by an admin gets one too. */
function genPoster(m){
  const title=String(m[0]||''),year=m[1],genre=String(m[2]||''),rating=Number(m[3])||0,emoji=m[6]||'🎬',h=((+m[7])||200)%360,src=m[8];
  const X=s=>String(s).replace(/[&<>"']/g,ch=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[ch]));
  let L=[],cur='';
  title.toUpperCase().split(/\s+/).filter(Boolean).forEach(w=>{if(cur&&(cur+' '+w).length>12){L.push(cur);cur=w;}else cur=cur?cur+' '+w:w;});
  if(cur)L.push(cur);
  if(L.length>6){L=L.slice(0,6);L[5]=L[5].slice(0,10)+'…';}
  const mx=Math.max(1,...L.map(s=>s.length));
  const fs=Math.max(22,Math.min(46,Math.floor(185/(1.08*L.length)),Math.floor(350/(mx*0.66))));
  const y0=350+fs,base=y0+(L.length-1)*fs*1.08+30;
  const rnd=(()=>{let a=h+1;return()=>{a=(a+0x6D2B79F5)|0;let t=Math.imul(a^a>>>15,1|a);t=(t+Math.imul(t^t>>>7,61|t))^t;return((t^t>>>14)>>>0)/4294967296;};})();
  const c1='hsl('+((h+40)%360)+' 70% 70%)';
  let art='<circle cx="200" cy="230" r="150" fill="#fff" opacity=".1"/><circle cx="200" cy="230" r="95" fill="#fff" opacity=".1"/>';
  if(genre==='Romance')art=[[40,120,60],[300,90,90],[220,220,50],[60,300,80],[320,330,60]].map(([x,y,s])=>`<text x="${x}" y="${y}" font-size="${s}" fill="#fff" opacity=".22">♥</text>`).join('');
  else if(genre==='Sci-Fi'||genre==='Fantasy'){art='';for(let i=0;i<40;i++)art+=`<circle cx="${10+rnd()*380|0}" cy="${10+rnd()*320|0}" r="${[1.5,2,3][rnd()*3|0]}" fill="#fff" opacity=".7"/>`;art+=`<circle cx="200" cy="230" r="150" fill="none" stroke="${c1}" stroke-width="2" opacity=".5"/><circle cx="200" cy="230" r="105" fill="none" stroke="${c1}" stroke-width="2" opacity=".4"/>`;}
  else if(['Horror','Mystery','Crime','Thriller'].includes(genre)){art='';for(let x=30;x<400;x+=70)art+=`<rect x="${x}" y="0" width="14" height="600" fill="#000" opacity=".25"/>`;art+='<circle cx="200" cy="230" r="130" fill="#000" opacity=".25"/>';}
  else if(genre==='Action'||genre==='Adventure'||genre==='War'||genre==='Western'){art='';for(let x=100;x<560;x+=110)art+=`<polygon points="${x},0 ${x+60},0 ${x-120},600 ${x-180},600" fill="#fff" opacity=".07"/>`;}
  else if(['Animation','Family','Comedy','Music'].includes(genre))art=[[70,90,60],[330,150,85],[180,330,50],[350,360,40],[40,330,45]].map(([x,y,r])=>`<circle cx="${x}" cy="${y}" r="${r}" fill="#fff" opacity=".13"/>`).join('');
  const lines=L.map((t,i)=>`<text x="200" y="${Math.round(y0+i*fs*1.08)}" text-anchor="middle" font-size="${fs}" font-weight="800" fill="#fff" letter-spacing="1">${X(t)}</text>`).join('');
  const svg=`<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 400 600" font-family="Impact,'Arial Narrow',Oswald,sans-serif"><defs><linearGradient id="g" x1="0" y1="0" x2=".6" y2="1"><stop offset="0" stop-color="hsl(${h} 60% 38%)"/><stop offset="1" stop-color="hsl(${(h+30)%360} 55% 10%)"/></linearGradient><linearGradient id="s" x1="0" y1="0" x2="0" y2="1"><stop offset=".45" stop-color="#000" stop-opacity="0"/><stop offset="1" stop-color="#000" stop-opacity=".75"/></linearGradient></defs><rect width="400" height="600" fill="url(#g)"/>${art}<rect width="400" height="600" fill="url(#s)"/><text x="200" y="270" text-anchor="middle" font-size="130" font-family="'Apple Color Emoji','Segoe UI Emoji','Noto Color Emoji',sans-serif">${X(emoji)}</text>${lines}<text x="200" y="${Math.round(base)}" text-anchor="middle" font-size="17" fill="#fff" opacity=".85" letter-spacing="3">${X(genre.toUpperCase())} · ${X(year)}</text><rect x="22" y="22" width="100" height="34" rx="4" fill="#f5c518"/><text x="72" y="46" text-anchor="middle" font-size="19" font-weight="800" fill="#111">${src==='tmdb'?'TMDB':'IMDb'} ${rating.toFixed(1)}</text><rect x="6" y="6" width="388" height="588" fill="none" stroke="#fff" stroke-opacity=".25" stroke-width="2"/></svg>`;
  return 'data:image/svg+xml;charset=utf-8,'+encodeURIComponent(svg);
}
const _gp={};
const genFor=n=>{if(_gp[n])return _gp[n];const m=M.find(x=>x[0]===n);return m?(_gp[n]=genPoster(m)):'';};
/* A movie's picture: the one set in the database (admin upload or link), and if there is none or it cannot load, the designed poster. */
const posterSrc=n=>POSTER[n]||genFor(n);
const imgTag=(n,cls)=>{const real=POSTER[n],gen=genFor(n);return `<img class="${cls||'pimg'}" referrerpolicy="no-referrer" src="${esc(real||gen)}" data-alt="${real?esc(gen):''}" alt="${esc(n)}" loading="lazy" decoding="async" onload="this.parentNode.classList.add('has-img','has-svg')" onerror="if(this.dataset.alt){this.src=this.dataset.alt;this.dataset.alt=''}else this.remove()">`};

/* Trailers: every movie has a "Watch trailer" button that opens a YouTube search for its official trailer.
   To play a trailer inside the popup, put the YouTube link in the database: UPDATE movies SET trailer_url='https://www.youtube.com/watch?v=...' WHERE title='Inception'; */
const TRAILER=BOOT.trailers||{};
const ytId=v=>{const m=String(v||'').match(/(?:v=|youtu\.be\/|embed\/)([\w-]{11})/);return m?m[1]:(/^[\w-]{11}$/.test(v||'')?v:'')};
const trailerSearch=n=>{const m=M.find(x=>x[0]===n);return 'https://www.youtube.com/results?search_query='+encodeURIComponent(n+' '+(m?m[1]:'')+' official trailer')};

/* A movie card (same look as the Browse page) and the clicks on it: heart = like, card = details popup. */
function cardHtml(m,i,liked){
  const on=liked.includes(m[0]);
  return `<article class="poster" data-n="${esc(m[0])}" tabindex="0" style="background:linear-gradient(160deg,hsl(${m[7]} 28% 30%),hsl(${m[7]+20} 30% 10%));animation-delay:${i*40}ms">${imgTag(m[0])}<span class="star">⭐ ${m[3].toFixed(1)}</span><div class="em">${m[6]}</div><div><h3>${esc(m[0])}</h3><small>${esc(m[2])} · ${m[1]}</small></div><button class="heart" aria-pressed="${on}" aria-label="${on?'Remove from':'Add to'} my list" data-n="${esc(m[0])}">${on?'❤':'♡'}</button></article>`;
}
function wireCards(box,afterLike){
  box.addEventListener('click',async e=>{
    const h=e.target.closest('.heart');
    if(h){e.stopPropagation();
      if(!CS.user()){location.href='login.html?next='+(location.pathname.split('/').pop()||'index.html');return;}
      try{await CS.toggleLike(h.dataset.n);}catch(err){alert(err.message);return;}
      if(afterLike)afterLike();return;}
    const p=e.target.closest('.poster');if(p)MoviePopup.show(p.dataset.n,{again:false});});
  box.addEventListener('keydown',e=>{if(e.key==='Enter'&&e.target.classList.contains('poster'))MoviePopup.show(e.target.dataset.n,{again:false});});
}

/* Talks to the PHP files in api/. The browser keeps a copy of the user's data in BOOT so the pages stay fast. */
const CS={
  user(){const u=BOOT.user;return u?{id:u.id,email:u.email,username:u.username,name:u.username||String(u.email).split('@')[0]}:null},
  needsUsername(){return !!BOOT.user&&!BOOT.user.username},
  list(){return BOOT.likes.slice()},
  watch(){return BOOT.watch||{}},
  async setWatch(title,status){const j=await CS.api('api/watchlist.php',{movie:title,status});BOOT.watch=j.watch;return j.watch},
  userRatings(movie){return BOOT.ratings[movie]||[]},
  async api(path,data){
    const opt=data===undefined?{credentials:'same-origin'}:{method:'POST',credentials:'same-origin',headers:{'Content-Type':'application/json','X-CS':'1'},body:JSON.stringify(data)};
    let r;try{r=await fetch(path,opt)}catch(e){throw new Error('Cannot reach the server. Is XAMPP (Apache and MySQL) running?')}
    let j=null;try{j=await r.json()}catch(e){}
    if(!r.ok||!j||j.error){const er=new Error((j&&j.error)||'Something went wrong. Please try again.');er.step=j&&j.step;er.status=r.status;throw er;}
    return j;},
  async refresh(){const j=await CS.api('api/auth.php?action=state');BOOT.user=j.user;BOOT.likes=j.likes;BOOT.watch=j.watch||{};BOOT.ratings=j.ratings;},
  async login(email,password){const j=await CS.api('api/auth.php',{action:'login',email,password});BOOT.user=j.user;await CS.refresh();},
  async register(email,password){const j=await CS.api('api/auth.php',{action:'register',email,password});BOOT.user=j.user;await CS.refresh();},
  async logout(){await CS.api('api/auth.php',{action:'logout'});BOOT.user=null;BOOT.likes=[];BOOT.watch={};},
  async setUsername(name){const j=await CS.api('api/auth.php',{action:'username',username:name});BOOT.user=j.user;await CS.refresh();},
  usernameFormat(name){return /^[A-Za-z][A-Za-z0-9_.]{2,19}$/.test(String(name||'').trim())?'':'Use 3 to 20 characters: letters, numbers, _ or . and start with a letter.'},
  async checkUsername(name){const j=await CS.api('api/auth.php?action=check&username='+encodeURIComponent(name));return j.message||''},
  async toggleLike(title){const j=await CS.api('api/likes.php',{movie:title});BOOT.likes=j.likes;return j.liked},
  async rate(movie,stars){const j=await CS.api('api/ratings.php',{movie,stars});BOOT.ratings[movie]=j.ratings;return j}
};

document.addEventListener('DOMContentLoaded',()=>{
  const u=CS.user(),b=document.querySelector('nav a.btn');
  if(u&&b){b.textContent='👤 '+u.name.toUpperCase();b.title='My profile ('+u.email+')';b.href='profile.html';
    if(BOOT.user.role==='admin'){const a=document.createElement('a');a.href='admin.html';a.textContent='Admin';b.parentNode.insertBefore(a,b);}}
  if(BOOT.error){
    const d=document.createElement('div');
    d.setAttribute('role','alert');
    d.style.cssText='position:fixed;left:0;right:0;top:0;z-index:50;background:#b3261e;color:#fff;padding:10px 16px;text-align:center;font:600 15px sans-serif';
    d.textContent=BOOT.error==='nophp'
      ?'The database is not connected. Open this site through XAMPP (Apache + MySQL running), for example http://localhost/cinesuggest/'
      :'Cannot use the database. '+(BOOT.detail?'Reason: '+BOOT.detail+' ':'')+'Open tools/check.php (for example http://localhost/cinesuggest/tools/check.php) to see what to fix.';
    document.body.appendChild(d);
  }
});

/* Movie details popup, shared by the Browse and Genres pages.
   Shows posters, IMDb, Rotten Tomatoes, user ratings from the database, trailer, rating stars and the like button.
   Use:  MoviePopup.show("Inception")   or   MoviePopup.show("Inception",{again:true})  for Surprise me. */
const MoviePopup=(function(){
  const MOODN={'feel-good':'Feel-good','light':'Light-hearted','intense':'Intense'},OCCN={family:'Family night',late:'Late-night watch',short:'Under 2 hours'};
  const page=()=>location.pathname.split('/').pop()||'index.html';
  const css=`
dialog{border:2px solid var(--line);border-top:5px solid var(--peach);border-radius:4px;background:var(--card);color:var(--ink);max-width:520px;width:calc(100% - 32px);padding:26px;max-height:90vh;overflow:auto}
dialog::backdrop{background:rgba(0,0,0,.7)}
dialog h2{font-size:34px}
.tags{display:flex;flex-wrap:wrap;gap:8px;margin:12px 0}
.tags span{border:2px solid var(--mint);color:var(--mint);border-radius:3px;padding:2px 12px;font-weight:700;font-size:13px}
.more{display:grid;gap:8px;margin:10px 0 16px}
.more button{display:flex;gap:12px;align-items:center;text-align:left;background:var(--bg);border:2px solid var(--line);border-left:4px solid var(--mint);border-radius:3px;color:var(--ink);padding:8px 12px;font:600 16px Oswald,sans-serif;cursor:pointer}
.more button:hover{border-color:var(--peach)}
.dact{display:flex;gap:10px;flex-wrap:wrap}
.scores{display:grid;grid-template-columns:repeat(3,1fr);gap:8px;margin:14px 0}
.scores div{background:var(--bg);border:2px solid var(--line);border-top:3px solid var(--peach);border-radius:3px;padding:8px 10px}
.scores small{display:block;color:var(--mute);font:600 12px Oswald,sans-serif;letter-spacing:.06em;text-transform:uppercase}
.scores b{font:700 24px Oswald,sans-serif}.scores b i{font-size:13px;font-style:normal;color:var(--mute)}
.scores em{display:block;font-size:12px;color:var(--mute);font-style:normal}
.lbl{font:600 14px Oswald,sans-serif;letter-spacing:.05em;color:var(--mute);text-transform:uppercase;display:block;margin:12px 0 6px}
.urate{display:grid;gap:6px;max-height:140px;overflow:auto}
.urate div{display:flex;justify-content:space-between;background:var(--bg);border-left:4px solid var(--mint);border-radius:3px;padding:6px 12px;font-weight:600}
.st{color:var(--peach);letter-spacing:.1em}
.rate{display:flex;gap:4px;align-items:center;flex-wrap:wrap}
.rate button{background:none;border:0;font-size:30px;line-height:1;color:var(--line);cursor:pointer;padding:0 2px}
.rate button.on{color:var(--peach)}
.rate button:hover{transform:scale(1.2)}
.phead{width:auto;max-width:100%;height:250px;object-fit:contain;border-radius:3px;margin:0 auto 12px;display:block}
.tbox{position:relative;padding-top:56.25%;margin:10px 0;background:#000;border-radius:3px;overflow:hidden}
.tbox iframe{position:absolute;inset:0;width:100%;height:100%;border:0}
.tact{display:flex;gap:10px;flex-wrap:wrap;align-items:center;margin:12px 0 4px}
.tact a{color:var(--mint);font-weight:700}
.tact a.btn{color:var(--on)}
@media(max-width:480px){.scores{grid-template-columns:1fr}}`;
  let dlg=null,cur=null,again=false,onChange=null;
  const starsTxt=n=>'★'.repeat(n)+'☆'.repeat(5-n);

  function show(n,o){
    ensure();
    const m=M.find(x=>x[0]===n);if(!m)return;
    cur=n;if(o&&'again' in o)again=!!o.again;
    const more=M.filter(x=>x[0]!==n&&(x[2]===m[2]||x[4].some(k=>m[4].includes(k)))).sort((a,b)=>(b[2]===m[2])-(a[2]===m[2])||b[3]-a[3]).slice(0,3);
    const on=CS.list().includes(n),u=CS.user(),us=CS.userRatings(n),next=page(),w=CS.watch()[n]||'';
    const avg=us.length?us.reduce((a,r)=>a+r.stars,0)/us.length:null;
    const mine=(us.find(r=>r.mine)||{}).stars||0;
    dlg.innerHTML=`<div>${imgTag(n,'phead')}</div><h2>${m[6]} ${esc(m[0])}</h2><p class="sub" style="margin:6px 0">${m[2]} · ${m[1]}</p>
  <div class="scores">
    <div><small>${m[8]==='tmdb'?'TMDB':'IMDb'}</small><b>⭐ ${m[3].toFixed(1)}<i>/10</i></b></div>
    <div><small>Rotten Tomatoes</small><b>🍅 ${RT[n]??'–'}<i>%</i></b></div>
    <div><small>CineSuggest users</small><b>${avg?'👥 '+avg.toFixed(1)+'<i>/5</i>':'👥 –'}</b><em>${us.length} rating${us.length===1?'':'s'}</em></div>
  </div>
  <div class="tags">${m[4].map(k=>`<span>${MOODN[k]}</span>`).join('')}${m[5].map(k=>`<span>${OCCN[k]}</span>`).join('')}</div>
  <span class="lbl">Trailer</span>
  <div class="tact">${ytId(TRAILER[n])?`<button class="btn" type="button" data-trailer="${ytId(TRAILER[n])}">▶ PLAY TRAILER</button><a href="${trailerSearch(n)}" target="_blank" rel="noopener">More on YouTube ↗</a>`:`<a class="btn" href="${trailerSearch(n)}" target="_blank" rel="noopener">▶ WATCH TRAILER ON YOUTUBE</a>`}</div>
  <div id="tvid"></div>
  <span class="lbl">What users rated</span>
  <div class="urate">${us.length?us.map(r=>`<div><span>👤 ${esc(r.name)}</span><span class="st">${starsTxt(r.stars)}</span></div>`).join(''):'<p class="note" style="margin:0">Nobody has rated this yet. Be the first.</p>'}</div>
  <span class="lbl">Your rating</span>
  ${u&&u.username?`<div class="rate" role="group" aria-label="Rate this movie">${[1,2,3,4,5].map(i=>`<button type="button" class="${i<=mine?'on':''}" data-rate="${i}" aria-label="${i} star${i>1?'s':''}">★</button>`).join('')}</div>`:u?`<a class="btn" href="login.html?next=${next}">CHOOSE A USERNAME TO RATE</a>`:`<a class="btn" href="login.html?next=${next}">SIGN IN TO RATE</a>`}
  <span class="lbl">More like this</span>
  <div class="more">${more.map(x=>`<button data-open="${esc(x[0])}"><span>${x[6]}</span>${esc(x[0])}<span style="margin-left:auto;color:var(--peach)">⭐ ${x[3].toFixed(1)}</span></button>`).join('')}</div>
  <div class="dact">${again?'<button class="btn" data-again>🎲 ANOTHER ONE</button>':''}<button class="btn" data-fav="${esc(n)}">${on?'❤ REMOVE FROM LIST':'♡ ADD TO MY LIST'}</button><button class="btn" style="background:transparent;color:var(--ink);border:2px solid ${w==='want'?'var(--peach)':'var(--line)'}" data-watch="want">${w==='want'?'🕒 IN WATCHLIST ✕':'🕒 WATCH LATER'}</button><button class="btn" style="background:transparent;color:var(--ink);border:2px solid ${w==='watched'?'var(--peach)':'var(--line)'}" data-watch="watched">${w==='watched'?'✅ WATCHED ✕':'✅ MARK WATCHED'}</button><button class="btn" style="background:transparent;color:var(--ink);border:2px solid var(--line)" data-close>CLOSE</button></div>`;
    if(!dlg.open)dlg.showModal();
  }

  async function setWatchFromPopup(kind){
    if(!CS.user()){location.href='login.html?next='+page();return;}
    const now=CS.watch()[cur]||'';
    try{await CS.setWatch(cur,now===kind?null:kind);}catch(e){alert(e.message);return;}
    if(onChange)onChange(cur);
    show(cur);
  }

  async function toggleLike(n){
    if(!CS.user()){location.href='login.html?next='+page();return;}
    try{await CS.toggleLike(n);}catch(e){alert(e.message);return;}
    if(onChange)onChange(n);
    if(dlg&&dlg.open)show(cur);
  }

  function ensure(){
    if(dlg)return;
    const st=document.createElement('style');st.textContent=css;document.head.appendChild(st);
    dlg=document.createElement('dialog');
    (document.body||document.documentElement).appendChild(dlg);
    dlg.addEventListener('close',()=>{dlg.innerHTML='';});
    dlg.addEventListener('click',e=>{
      const t=e.target.closest('button');
      if(t&&t.dataset.open)show(t.dataset.open);
      else if(t&&t.dataset.fav)toggleLike(t.dataset.fav);
      else if(t&&t.dataset.trailer){document.getElementById('tvid').innerHTML=`<div class="tbox"><iframe src="https://www.youtube-nocookie.com/embed/${t.dataset.trailer}?autoplay=1&rel=0" title="Trailer" allow="autoplay; encrypted-media; fullscreen" allowfullscreen></iframe></div>`;t.hidden=true;}
      else if(t&&t.dataset.watch){setWatchFromPopup(t.dataset.watch);}
    else if(t&&t.dataset.rate){CS.rate(cur,+t.dataset.rate).then(()=>show(cur)).catch(err=>alert(err.message));}
      else if(t&&t.hasAttribute('data-again')){const o=M.filter(x=>x[0]!==cur);show(o[Math.random()*o.length|0][0]);}
      else if((t&&t.hasAttribute('data-close'))||e.target===dlg)dlg.close();
    });
  }

  return{
    show,
    /* the page can ask to be told when a like changes, to refresh its own hearts */
    onLikeChange(fn){onChange=fn;},
    refresh(){if(dlg&&dlg.open&&cur)show(cur);},
    isOpen(){return !!dlg&&dlg.open;}
  };
})();

/* Simple background animation: two soft glowing orbs drifting slowly, a gentle breathing glow at the top, and a few dust dots floating up.
   Everything is moved by the browser GPU (CSS only), so it stays smooth. Turned off when the device asks for reduced motion. */
(function(){
  const css='#fx{position:fixed;inset:0;z-index:-1;pointer-events:none;overflow:hidden}'+
  '#fx .orb{position:absolute;border-radius:50%;opacity:.22;will-change:transform;animation:fxorb 24s ease-in-out infinite alternate}'+
  '#fx .o1{width:520px;height:520px;top:-150px;right:-130px;background:radial-gradient(circle,var(--peach,#ff6a1a) 0,transparent 68%)}'+
  '#fx .o2{width:460px;height:460px;bottom:-170px;left:-150px;background:radial-gradient(circle,var(--lilac,#3f6fa8) 0,transparent 68%);animation-duration:30s;animation-delay:-10s}'+
  '@keyframes fxorb{to{transform:translate(70px,50px) scale(1.12)}}'+
  '#fx .top{position:absolute;left:50%;top:-35vh;width:90vw;height:75vh;margin-left:-45vw;background:radial-gradient(ellipse at 50% 35%,rgba(255,106,26,.16),transparent 65%);animation:fxpulse 9s ease-in-out infinite alternate}'+
  '@keyframes fxpulse{from{opacity:.5}to{opacity:1}}'+
  '#fx i{position:absolute;bottom:-12px;border-radius:50%;opacity:0;animation:fxrise linear infinite}'+
  '@keyframes fxrise{0%{transform:translateY(0);opacity:0}12%{opacity:.75}85%{opacity:.45}100%{transform:translateY(-105vh);opacity:0}}'+
  '@media(prefers-reduced-motion:reduce){#fx .orb,#fx .top{animation:none}#fx i{display:none}}';
  function go(){
    if(document.getElementById('fx'))return;
    const st=document.createElement('style');st.textContent=css;document.head.appendChild(st);
    const d=document.createElement('div');d.id='fx';d.setAttribute('aria-hidden','true');
    let h='<div class="top"></div><div class="orb o1"></div><div class="orb o2"></div>';
    const cols=['#ffb066','#ff6a1a','#c9a24a','#7fa6d8'];
    for(let n=0;n<16;n++){const s=2+Math.random()*2;
      h+='<i style="left:'+(Math.random()*100).toFixed(1)+'%;width:'+s.toFixed(1)+'px;height:'+s.toFixed(1)+'px;background:'+cols[n%4]+';animation-duration:'+(16+Math.random()*14).toFixed(1)+'s;animation-delay:-'+(Math.random()*30).toFixed(1)+'s"></i>';}
    d.innerHTML=h;document.body.appendChild(d);
  }
  if(document.readyState==='loading')document.addEventListener('DOMContentLoaded',go);else go();
})();
