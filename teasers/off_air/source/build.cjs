const fs=require('node:fs');
const {sprites}=require('./pixels.cjs'),{song,sounds,soundset}=require('./audio.cjs');
const {scenes}=require('./city.cjs'),{cast}=require('./cast.cjs');
for(let m of ['cast','city','under','gear'])require('./'+m+'.cjs').build();
require('./gear.cjs').quests();
const parts=['street','docks','vault','spire'],bosses=['clerk','keel','choir','nell'];
const types=[
 ['meter','thug',19,120],['razor','slasher',17,200],['glass','thrower',16,240],['ram','brute',43,500],
 ['clerk','boss',103,2000],['keel','boss',138,3000],['choir','boss',164,4000],['nell','boss',220,7500],
 ['mute','slasher',18,220],['cinder','thrower',20,260],['conductor','boss',172,5000],['stoker','boss',186,6000]
];
const big=['ram','clerk','keel','choir','nell','conductor','stoker'];
const definition={
 seed:2189,player:{x:52,y:189,lives:4,speed:104,health:118,combo:['jab','hook','kick','uppercut'],special:'spin',grab:true,sprite:'oa-kit'},
 enemy_types:types.map(([id,base],i)=>({id,base,name:id==='nell'?'The Auctioneer':cast[id][0],sprite:'oa-'+id,...(id=>big.includes(id)?{radius:10,height:55,width:28}:{radius:7,height:48,width:22})(id)})),
 enemy_hp:Object.fromEntries(types.map(([id,,hp])=>[id,hp])),block_types:[],rules:[],sounds:soundset,
 items:[],inventory:true,decor_sprites:['rain','live','steam','coil','rail','arrow','code-0','code-1','code-2','code-3','code-4','code-5'].map(x=>'oa-'+x),story:[],
 map:{numbering:'worlds',per_world:3,layout:'grid'},levels:[]
};
const reels=['Rent tape','Cargo tape','Choir tape','Master tape'];
function item(id,name,use='',max=1,start=0){definition.items.push({id,name,use,max,start,look:'card',sprite:'oa-'+id})}
reels.forEach((s,i)=>item('reel'+i,s));item('aid','Throat drops','rules',4,1);item('amp','Overdrive','power',2);item('heart','Blank tape','',1);
item('shopkey','Shop key');item('fuse','Train fuse');item('pass','Dock pass');item('fuel','Fuel cell');item('badge','Choir badge');item('lullaby',"Mum's tape");
const block=(block,params={})=>({block,params}),all=(...children)=>({block:'all',children}),no=child=>({block:'not',children:[child]});
const section=(section,sw='bar')=>block('play_music_section',{section,switch:sw}),say=story=>block('show_story',{story}),msg=text=>block('show_message',{text}),mark=n=>block('add_score',{amount:n}),sfx=n=>block('play_sound',{sound:'oa-'+n}),gift=(item,count=1)=>block('give_own_item',{item,count}),has=item=>block('has_own_item',{item,count:1}),got=item=>block('own_item_is',{item}),iswave=wave=>block('wave_is',{wave}),phase=phase=>block('boss_phase_is',{phase}),is=type=>block('enemy_type_is',{type}),speed=percent=>block('set_boss_speed',{percent}),variable=(v,op,value)=>block('var_compare',{var:v,op,value});
function rule(list,event,condition,...actions){list.push({event,...condition&&{condition},actions,...(list!==definition.rules?{level_only:true}:{})})}
const shared=(...r)=>rule(definition.rules,...r);
types.forEach(([id,,,points])=>shared('enemy_destroyed',is(id),mark(points)));
shared('item_used',got('aid'),block('add_health',{amount:52}),msg('+52 HP'));
shared('combo_ended',block('hits_at_least',{hits:6}),mark(300),block('add_health',{amount:5}),block('add_multiplier',{value:.25}));
shared('life_lost',null,block('reset_multiplier'));
shared('life_lost',block('lives_at_most',{amount:0}),section('defeat','now'));
shared('move_hits',block('move_is',{move:'toss'}),mark(90));
shared('item_taken',got('heart'),mark(1500),msg('BLANK TAPE  +1500'));
const roles={K:['player','Kit'],N:['oa-rx','Nell / radio'],E:['oa-rx','Echo'],A:['nell','Auctioneer'],V:['','Vesper Public Radio'],S:['',''],M:['meter','Meter Man'],C:['clerk','Collector'],B:['keel','Keel'],Q:['choir','Choir'],D:['oa-dial','Dial'],O:['oa-odile','Odile'],W:['oa-wren','Wren'],L:['conductor','The Conductor'],T:['stoker','The Stoker']};
function story(id,name,lines,show='bubbles'){
 definition.story.push({id,name,show,speed:show==='bubbles'?'normal':'fast',lines:lines.map(v=>{let [who,n]=roles[v[0]];return {who,name:n,text:v.slice(2)}})});return id
}
const tick=(id,text,top=false)=>story(id,id.replaceAll('-',' '),['S '+text],top?'top':'bottom');
story('open','A familiar voice',[
 'S VESPER, 2189. Every month the city takes a little more of your voice for rent.',
 'K This is Kit on pirate FM. My sister Nell went to pay our bill. Six months. Still no word.',
 'N Kit? Tap the mic twice if you hear me.',
 'K Nell! Where are you?',
 'N Up in the Spire. At dawn they sell every voice on our street. Bring me the four tapes. I can stop the sale.',
 'N Look for yellow arrows. Smash the crate below, grab the tape, then hold UP at the door. Miss it? Go right for a backup.'
]);
story('gate','The shortcut',[
 'N That tape works like a key. Hold UP in the doorway to skip the market, or go right and raid their backup.',
 'K I can hear Mum singing on it. She stopped singing before I left school.'
]);
story('toll','Due notice',['C You used to read my daughter the weather every morning. On that illegal little station.','K She liked the storms.','C She liked hearing someone say her street still existed.']);
story('port','Cargo manifest',['N They pack voices in dry ice. The second tape is by the cranes.','K This crate says N. VALE. Dispatch date is tomorrow.','N Then we still have time.']);
story('ship','A bad reference',['B Your sister paid me to move these. Right here on this deck.','K My sister has been locked up for six months.','B Ask her who signed my cast.']);
story('bank','The vaults',['K Nell, did you sign a tug captain’s cast?'.replace('’',"'"),'N Kit? Tap the mic twice if you hear me.','K You said that already.','N Sorry. Bad reception. Find the Choir tape.']);
story('mirror','Voice test',['Q Please state the name of the first person you loved.','K Nell.','Q Which one?']);
story('spire','A second breath',['N Last tape. The master. They use it to start the auction.','K If I pull the plug, what happens to you?','N Can we leave the radio on a little longer?']);
story('truth','Two voices',[
 'K Four tapes. Unlocking the booth. Nell, step back.',
 "A Stop. You're letting the city hear my private line.",
 'K That voice. Nell? Then who have I been talking to?',
 'N The last six seconds of her voice at the rent desk. They grew me from that.',
 'A I was never a prisoner. I built the auction. I sent my copy down the wire to get those tapes.',
 'K You sent me to collect the voices you need to sell.',
 'E She gave me her memories, too. I remember how to open the returns line.',
 'A I bought our whole block another winter. You break this rig, they cut the heat.',
 'K Boiler Zero is lit. Wren has the valves. There is nothing left to cut.',
 'K Put me on the air. Let the block vote.',
 'A Bidding opens now.'
]);
story('end','The returns line',[
 'S Kit rips the auction lead from Nell’s suit and plugs it into the returns line.'.replace('’',"'"),
 'K Vesper, can you hear me? Tap twice.',
 'S A tap on a radiator. Two on a tram window. A thousand hands on the pipes.',
 'A They’ll freeze.'.replace('’',"'"),
 'K Put your hand on the pipe, Nell.',
 'S It is warm. It has been warm since Boiler Zero.'
]);
story('saved','A voice of her own',['E Did you save room for me?','K Four originals, one blank tape. Pick a name.','E Echo. And tomorrow I want to read the weather.','S At 06:01, Vesper hears its first forecast in a voice nobody owns.']);
story('quiet','Dead air',['K Echo?','S The radio gives two soft clicks. Then the carrier fades.','K This was Kit and Echo, broadcasting from a free city.','S A blank tape and four originals could have kept one more voice on air.']);
story('spare','The spare',['N The repairman in the night market keeps a blank tape. You can record a person on one of those.',"K So the long way's worth a look.",'N Yes. And keep all four originals. Copies lose the quiet parts.']);
const notices=[
 'VPR  /  RENT DUE AT DAWN     +     J to hit   K to jump   L to spin   I for your bag',
 'MARKET  /  Unlicensed blanks seized. Last one seen behind the noodle stand.',
 'COLLECTION OFFICE  /  A six-hit streak pays 300 points and restores 5 HP.',
 'PIER 7  /  Crew tip   Walk into a guard to grab. Hold a direction and hit to throw.',
 'DRY DOCK  /  Jump, then hit to kick. Aim for the throwers in green.',
 'TUG 06  /  Move up or down when the deck boss winds up. Watch the floor.',
 'COLD STORAGE  /  Remember to report any conversation with your own voice.',
 'COPY ROOM  /  The green Pitchers repair nearby guards. Take them out first.',
 'GLASS CHOIR  /  Your special costs 8 HP on contact. Make the whole crowd pay.',
 'RELAY 4  /  Final collection. All microphones must face the Spire.',
 'MASTER BUS  /  We regret the silence. Normal service will resume at auction.',
 'AUCTION HALL  /  LOT 001   Neon Row   8,403 voices   Bidding opens at dawn.'
];
const plots=[
// One array per location. Each nested array is one screen lock.
// Group string, entry edge, gap, movement, release threshold, speed, damage.
 [[['mm','right',1.2],['rm','right',.8]],[['mmr','both',.65]]],
 [[['mr','left',.4],['mg','right',.6]]],
 [[['mm','both',1]],[['C','right',0]]],
 [[['gm','right',.85],['rr','both',.4]],[['hm','right',.9],['r','left',0]]],
 [[['grm','both',.8],['hm','left',.8]]],
 [[['hh','right',1.6]],[['B','left',0,'rush',0,118,106]]],
 [[['ggm','both',.7],['rr','right',.8,'ambush']],[['hmr','both',.45],['gr','right',.56]]],
 [[['hgm','right',.65],['rgr','both',.7]]],
 [[['rgm','both',.5],['hr','right',.7]],[['Q','right',0]]],
 [[['rrm','both',.38,'rush'],['gh','right',.8]],[['hmr','both',.4],['rrg','both',.75]]],
 [[['rhr','both',.6],['ghm','right',.65],['rr','left',.55]]],
 [[['mrh','both',.6],['grm','right',.55]],[['A','right',0,'brawl',0,116,112]]]
];
const foe={u:'mute',c:'cinder',L:'conductor',T:'stoker',m:'meter',r:'razor',h:'ram',g:'glass',C:'clerk',B:'keel',Q:'choir',A:'nell'};
const intro=['open','port','bank','spire'], confront=['toll','ship','mirror','truth'];
for(let i=0;i<12;i++){
 let w=Math.floor(i/3),slot=i%3,main=slot===0,detour=slot===1,battle=slot===2,part=parts[w],reel='reel'+w,final=i===11;
 let D={start:{x:52,y:189},field:{width:320,height:240,scroll:'walk'},segments:[],waves:[],blocks:[],sections:[],enemies:[],props:[],placed_items:[],exits:[],story_spots:[],decor:[],music:{song:song.song_id,start_section:i===0?'intro':part},rules:[]};
 const R=(...r)=>rule(D.rules,...r),prop=(x,y,holds,type='crate')=>D.props.push({x,y,type,holds}),deco=(id,x,y,place='behind',flip=false)=>D.decor.push({sprite:'oa-'+id,x,y,place,flip}),place=(item,x,y)=>D.placed_items.push({id:'piece-'+item,item,x,y}),spot=(story,x)=>D.story_spots.push({id:'at-'+story,x,y:186,story,again:false});
 let total=0;
 const wave=(id,seg,cfg,cue=false)=>{
  let [letters,spawn,gap,path='default',next_left=0,speed=93+5*w,strength=80+7*w]=cfg;
  let groups=[];for(let ch of letters){let type=foe[ch];if(groups.at(-1)?.type===type)groups.at(-1).count++;else groups.push({type,count:1})}
  D.waves.push({id,name:cue?'Reinforcements':letters.length===1&&/[A-Z]/.test(letters)?cast[foe[letters]][0]:'Patrol '+(D.waves.length+1),segment:seg,groups,spawn,delay:0,next_left,path,speed,strength,gap,on_cue:cue});
 };
 plots[i].forEach((list,j)=>{
  let id='block-'+i+'-'+j, length=detour?404:battle&&j===1?352:j===0?(i===0?354:402):430;
  D.segments.push({id,name:scenes[i]+(j?' / East':' / West'),length,look:['street','harbor','arcade','rooftop'][w],picture:'oa-stage-'+i});
  total+=length;
  list.forEach((cfg,k)=>{
   if(k===0&&[3,7,9,10].includes(i)&&list.length>1)cfg[4]=1;
  let key='wave-'+i+'-'+j+'-'+k;wave(key,id,cfg);
   if((main&&j===1||detour||battle&&j===0&&i!==2)&&k===0)R('wave_started',iswave(key),section('ambush','beat'));
  });
  if(main&&j===1||detour||battle&&j===0&&i!==2)R('segment_cleared',block('segment_is',{segment:id}),section(part));
 });
 // The first stop of a world is told once. Coming back for a quest has its own words.
 const first=[variable('under','==',0),variable('works','==',0),variable('train','==',0)][w];
 if(main)R('level_start',first||null,say(intro[w]));
 R('level_start',first||null,say(tick('news-'+(i+1),notices[i],i===6||i===10)));
 if(main){
  const px=total-[175,122,198,150][w],py=[211,163,211,167][w];
  prop(148,w%2?217:160,w===1?'pipe':'aid','barrel');
  prop(total-342,184,w===0?'pipe':w===2?'power':'meal');
  prop(px,py,reel,w===1||w===3?'barrel':'crate');deco('arrow',px,py-33);
  D.exits.push({id:'lift-'+w,name:'Tape reader',x:total-52,to:'oa'+(i+2),look:w%2?'stairs':'door',open:false,needs:reel,keeps:true});
  R('item_taken',got(reel),mark(1200),block('add_var',{var:'originals',value:1}),sfx('signal'),...(w===0?[say('gate')]:[msg('TAPE FOUND   UP AT GATE')]));
  R('exit_taken',null,mark(400));
  if(i===0)spot('spare',380);
  let warn=tick('cache-'+w,['SMASH the marked crate. Collect the tape. Hold UP at the door or head right.','SMASH the marked barrel. Take the tape up the stairs. Right leads to Dry Dock.','Crack the marked crate. Hold UP with the tape or go right to the Copy Room.','Master tape in the marked barrel. Hold UP at the stairs or fight through the switchboard.'][w]);
  R('segment_started',first?all(first,block('segment_is',{segment:D.segments[1].id})):block('segment_is',{segment:D.segments[1].id}),say(warn));
  D.exits.push({id:'hatch-'+w,name:'Backup route',x:total-260,to:'oa'+(i+1),look:'hatch',open:false});
  R('level_complete',first?all(first,no(has(reel))):no(has(reel)),block('open_exit',{exit:'hatch-'+w}),msg('FIND TAPE OR GO RIGHT'));
  R('level_complete',first?all(first,has(reel)):has(reel),msg('UP AT GATE  /  OR GO RIGHT'));
 }else if(detour){
  let recovery=w?'backup':story('backup','Backup',['K Found a safety copy of the tape. The city keeps one in case a tenant dies.']);
  R('wave_destroyed',all(iswave(D.waves.at(-1).id),no(has(reel))),gift(reel),say(recovery));
  R('level_start',has(reel),gift('amp'),mark(350));
  prop(135,209,'meal','barrel');prop(total-74,166,w===2?'life':'power');
  if(i===1){place('heart',total-145,155);deco('arrow',total-145,133)}
  if(i===7)R('enemy_second',all(is('glass'),block('cooldown',{seconds:3})),block('add_hitpoints',{to:'near',amount:3}));
 }else{
  prop(118,157,'amp');prop(total-95,212,'meal','barrel');
  place('aid',total-265,155);
  R('boss_arrives',null,section(final?'truth':'boss',final?'now':'bar'),sfx('siren'),say(confront[w]));
  if(final)R('story_ended',block('story_is',{story:'truth'}),section('duel'));
  if(i===2)R('boss_phase',phase(2),block('drop_powerup',{kind:'pipe'}));
  if(i===5)R('boss_phase',phase(3),block('drop_powerup',{kind:'snack'}));
  if(i===8){
   R('boss_phase',phase(2),say(tick('harmony','GREEN PITCHER ONLINE   /   Cut the link to stop the Choir healing.')));
   R('enemy_second',all(is('glass'),block('boss_on_screen'),block('cooldown',{seconds:2})),block('add_hitpoints',{to:'bosses',amount:6}));
  }
  const signal='cue-'+w;
  wave(signal,D.segments[1].id,[['m','rr','gm','rm'][w],['left','both','both','both'][w],.75],true);
  R('boss_phase',phase(2),speed(110+w*3),block('send_wave',{wave:signal}),sfx('signal'),msg(['EVICTION ORDER','ALL HANDS','SECOND VOICE','BIDS ARE OPEN'][w]));
  R('boss_phase',phase(3),speed([125,156,132,147][w]),...(final?[section('overload','beat'),msg('TRANSMITTER EXPOSED')]:[block('set_music_speed',{percent:108}),msg('LAST CALL')]));
  if(final)R('boss_phase',all(phase(3),variable('originals','==',4)),block('give_powerup',{kind:'power'}),msg('FOUR MASTERS  /  DOUBLE DAMAGE'));
  if(final)R('boss_phase',all(phase(3),variable('originals','<',4)),block('spawn_enemy',{type:'razor',count:1,from:'left'}));
  if(!final){
   R('enemy_destroyed',is(bosses[w]),block('set_music_speed',{percent:100}),section(part),gift('aid'));
  }else{
   const archive=all(has('heart'),variable('originals','==',4),...reels.map((_,k)=>has('reel'+k)));
   R('enemy_destroyed',is('nell'),section('free','now'),block('stop_background_sound'));
   R('level_complete',null,say('end'));
   R('level_complete',has('lullaby'),say('mum-end'));
   R('level_complete',archive,say('saved'),mark(10000));
   R('level_complete',no(archive),say('quiet'));
  }
 }
 for(let x=0;x<total;x+=320){
  if(w===0)for(let y of [65,127])for(let u=32;u<320;u+=64)if(x+u<total)deco('rain',x+u,y,'behind',y===65);
  if(w===1&&x+100<total)deco('steam',x+100,142);
  if(w>=2&&x+25<total)deco('coil',x+25,115);
  if((i%3!==2||w===0)&&x+306<total)deco('rail',x+289,240,'front');
 }
 if(i===0)deco('live',66,107);else if(i===7||i===10)deco('live',151,105);
 if(battle&&i!==11)R('level_complete',null,block('win_game'));
 let level={id:'oa'+i,name:scenes[i],next:final?[]:[i===8?'u0':'oa'+(i+1)],place:(w===3?5:w)*9+slot};
 if(i)level.data=D;
 else {let {rules,start,...rest}=D;Object.assign(definition,rest);definition.rules.push(...rules)}
 definition.levels.push(level)
}
require('./quests.cjs')({definition,plan:{foe,cast,song},make:{rule,block,all,no,section,say,msg,mark,sfx,gift,has,got,iswave,phase,is,speed,variable,story,tick}});
// The board with the level code hangs where every level starts: x, and its lower edge.
const boards={oa0:[176,128],oa1:[160,128],oa2:[215,128],oa3:[212,120],oa5:[150,124],oa9:[232,124],oa11:[94,128],u0:[270,122],u1:[284,122],u2:[120,118],h0:[290,124],h1:[186,130],h2:[240,124],r1:[222,124]};
definition.levels.forEach(l=>{const [x,y]=boards[l.id]||[215,124];(l.data||definition).decor.unshift({sprite:'oa-code-'+Math.floor(l.place/9),x,y,place:'behind',flip:false})});
const doc={format_version:16,manifest:{format:'gamecrafters.game',game_id:'off-air-vesper-2189',title:'OFF AIR',author:'GameCrafters',genre:'arcade.brawler',min_runtime_version:'0.2.0',game_version:'1.1.0',required_features:[],player_modes:['solo'],guide:'Recover four recordings before dawn. Smash marked containers and hold Up at open doors. A locked door says what it needs: some keys turn up worlds later, and then you go back.\nWASD / arrows move. J hit. K jump. L spin. I bag. P pause.'},definition,assets:{songs:{[song.song_id]:song},sounds,sprites}};
const out=process.argv[2];
if(!out)throw 'node build.cjs <design.json>';
fs.writeFileSync(out,JSON.stringify(doc));
let levels=[definition,...definition.levels.slice(1).map(l=>l.data)];
console.log('Levels, segments, waves, stories, sprites, SFX:',levels.length,levels.flatMap(l=>l.segments).length,levels.flatMap(l=>l.waves).length,definition.story.length,Object.keys(sprites).length,Object.keys(sounds).length);
