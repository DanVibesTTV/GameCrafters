// Worlds 4 and 5, the rooms behind locked doors, and the quests that send Kit
// back to earlier worlds:
//   Train fuse   4-1 gives the shop key -> 1-1 opens Dial's shop (1-4) -> its fuse starts the train in 4-1
//   Fuel cell    5-1 gives the dock pass -> 2-1 opens Yard 9 (2-4) -> its fuel runs the lift in 5-1
// Odile (4-1) and Wren (5-1) give the keys and want the thing for them. Dial (1-4)
// wants the shop key for the fuse, and needs protection until the room is clear.
//   Mum's tape   optional: a badge in 4-2 -> 3-1 opens Lost Voices (3-4)
// Variables: under, train and works are 1 once 4-1, 4-2 and 5-1 were reached,
// fused, fueled and sung once the thing of a quest was found.
const {places}=require('./under.cjs');
module.exports=({definition,plan:{foe,cast,song},make})=>{
 const {rule,block,all,no,section,say,msg,mark,sfx,gift,has,got,iswave,phase,is,speed,variable,story,tick}=make;
 const set=(v,value)=>block('set_var',{var:v,value}),take=item=>block('take_own_item',{item,count:1}),send=wave=>block('send_wave',{wave}),open=exit=>block('open_exit',{exit}),segment=segment=>block('segment_is',{segment}),lives=amount=>block('add_lives',{amount});
 const yes=v=>variable(v,'>=',1),not=v=>variable(v,'==',0);
 const level=id=>{let l=definition.levels.find(l=>l.id===id);return l.data||definition};
 const met=npc=>block('npc_is',{npc}),helped=npc=>block('npc_was_helped',{npc});
 definition.npcs=[];
 // Someone to meet. What is not named here is as in a new NPC of the editor.
 function npc(id,name,more){definition.npcs.push({id,name,look:'worker',sprite:'oa-'+id,radius:7,move:'stay',talk:'',wants:'',count:1,thanks:'',reward:'',health:0,hunted:false,...more})}
 const stand=(D,id,x,y=160)=>(D.placed_npcs??=[]).push({id:'at-'+id,npc:id,x,y});
 function wave(D,id,seg,[letters,spawn,gap,path='default',next_left=0,pace=105,strength=97],cue=false){
  let groups=[];for(let ch of letters){let type=foe[ch];if(groups.at(-1)?.type===type)groups.at(-1).count++;else groups.push({type,count:1})}
  D.waves.push({id,name:cue?'Reinforcements':/[A-Z]/.test(letters)?cast[foe[letters]][0]:'Patrol '+(D.waves.length+1),segment:seg,groups,spawn,delay:0,next_left,path,speed:pace,strength,gap,on_cue:cue})
 }
 function area(id,place,next,look,part,plots,fill){
  const name=places[id][0],D={start:{x:52,y:189},field:{width:320,height:240,scroll:'walk'},segments:[],waves:[],blocks:[],sections:[],enemies:[],props:[],placed_items:[],exits:[],story_spots:[],decor:[],music:{song:song.song_id,start_section:part},rules:[]};
  let total=0;
  plots.forEach(({length,waves},j)=>{
   const seg=id+'-'+j;D.segments.push({id:seg,name:name+(j?' / East':' / West'),length,look,picture:'oa-stage-'+id});total+=length;
   waves.forEach((w,k)=>wave(D,seg+'-'+k,seg,w))
  });
  const last=D.segments.length-1,boss=/[A-Z]/.test(plots[last].waves[0][0]);
  if(!boss){
   rule(D.rules,'wave_started',iswave(id+'-'+last+'-0'),section('ambush','beat'));
   rule(D.rules,'segment_cleared',segment(id+'-'+last),section(part))
  }
  const deco=(sprite,x,y,where='behind',flip=false)=>D.decor.push({sprite:'oa-'+sprite,x,y,place:where,flip});
  fill({D,total,deco,R:(...r)=>rule(D.rules,...r),prop:(x,y,holds,type='crate')=>D.props.push({x,y,type,holds}),
   exit:(id,name,look,to,x,needs='',keeps=false)=>D.exits.push({id,name,look,to,x,open:false,...needs&&{needs},...keeps&&{keeps}})});
  for(let x=289;x+17<total;x+=320)deco('rail',x,240,'front');
  definition.levels.push({id,name,next:[next],place,data:D})
 }
 const long=(...sets)=>sets.map((waves,j)=>({length:j?430:402,waves})),fight=(first,boss)=>[{length:402,waves:first},{length:352,waves:[boss]}],room=(...waves)=>[{length:404,waves}];

 // --- Words ---------------------------------------------------------------------
 story('line-zero','Under the vaults',[
  'N The Spire sealed its lifts. But there was a train once. Line 0. It ran right under the Vaults and up to the Heatworks.',
  'K Who lives down here?',
  'N People who sold everything they could say. The city calls them Mutes. Now it pays them to hold the doors.',
  'K You know a lot about it, for someone in a cell.',
  'N I hear things.'
 ]);
 story('odile','The announcer',[
  'S A woman in a station cap writes on the wall in chalk.',
  'O [chalk] THE TRAIN IS FINE. THE FUSE IS GONE. DIAL HAS ONE.',
  'K Dial? The radio repairman on Neon Row? That shop has been locked for a year.',
  'O [chalk] MY SHOP TOO. MY KEY. GO UP THE STAIRS.',
  'K The platform speaker. "Mind the gap." That is you.',
  'O [chalk] EVERY STATION. EVERY DAY. I NEVER GOT A TICKET FOR IT.'
 ]);
 story('back-neon','Home again',['K Neon Row. I can see my own window from here.','N The repair shop is under the FM sign, one block on. The key is in your bag. Careful, the Mutes followed you up.']);
 story('dial-in','House call',['D Shop is shut. Unless that is Odile\'s key.','K She needs a fuse for the train.','D She always needs a fuse for the train. Get rid of your friends first, will you? And keep them off me.']);
 story('dial-out','One good fuse',[
  'D Last one in the city. Tell her I kept her recording. The real one. From before.',
  'K You could tell her yourself.',
  'D Get that train running, and I will.',
  'D One more thing. That sister of yours, on the radio. She never breathes in before she talks. Did you notice?'
 ]);
 story('dial-safe','Still standing',['D Thirty years of repairs, and the first customer who fixes something for me.']);
 story('train','All aboard',['O [chalk] FUSE BOX. FIRST DOOR. HOLD UP.','K Dial kept your voice. He says he will bring it down.','S Odile wipes the wall clean. She does not write anything for a while.']);
 story('badge','A borrowed face',['K A Choir badge. There was a door in Cold Storage that asked for one.','N Leave it. It is only lost property.','K You never told me to leave anything before.','N The stairs at the end of the platform go up to Cold Storage. If you must.']);
 story('letters','Lost property',['K Shelves and shelves. Every voice nobody paid for.','N Please hurry, Kit.']);
 story('mum',"Mum's tape",[
  "S One label is in handwriting Kit knows. TO MY GIRLS. NOT FOR SALE.",
  'K She did not stop singing. She hid it.',
  'N I remember this song. I remember her hands on the window. Kit, how do I remember that?',
  'K Because you were there.',
  'N Yes. I must have been.'
 ]);
 story('lamp','Last stop',['L Tickets.','K We have a fuse, a key and a very long night behind us.','L The Auctioneer rides free. Everyone else pays in words. How many have you got left?']);
 story('heat','The Heatworks',['K It is boiling in here. Upstairs people sleep in their coats.','N The city says there is not enough to go round.','K There is a river of it. Right there.']);
 story('wren','Locked out',[
  'W You are the one from the radio! Wren, dock crew. They sent us down here to shovel and locked our yard behind us.',
  'K I need the lift to the boilers.',
  'W Dead without a fuel cell. We have a hundred of them, in Yard 9, back at Breaker Quay. Take my dock pass.',
  'W Bring one back and I will show you what this place can really do.'
 ]);
 story('back-quay','Back on the pier',['K Breaker Quay. The crane lights are still on.','N Yard 9 is the locked door past the second row of containers. They have Cinders guarding it.']);
 story('yard-in','Yard 9',['K A hundred full cells. And they told the block there was nothing left.','N Someone signed for that.','K Who?','N The paper is wet. I can not read it.']);
 story('yard-out','One cell',['K Got one. Hold on, Wren.']);
 story('lift','Pressure',['W That is the one! Lift is on. Hold UP at the stairs.','W The old crew says Boiler Zero could heat the whole city for nothing. That is why it is switched off.']);
 story('shovel','Boiler Zero',['T No fire without an order.','K Who gives the order?','T Same lady who pays my coal. White hair. Never coughs.']);
 story('lit','It was always free',['S Boiler Zero wakes up. Far above, four thousand radiators start to tick.','W Hear that? That is the whole block. Nobody is cutting this again, I have the valves.','K Nell, did you see it? Nell?','N I saw it. I did not know, Kit. I promise you I did not know.']);
 story('mum-end','For my girls',["S Mum's tape turns. Two voices on the air know every word of it.",'A Turn it off.','A Please. Not off. Turn it up.']);
 const news={
  u0:tick('news-u0','LINE 0  /  This service has been suspended for 11 years. We apologise for the delay.'),
  u1:tick('news-u1','UNDERTOW  /  Lost property is kept in Cold Storage. Show your badge at the door.'),
  u2:tick('news-u2','LAST STOP  /  Please have your ticket, or your voice, ready for inspection.'),
  h0:tick('news-h0','HEATWORKS  /  Heat is a privilege. Report warm neighbours.'),
  h1:tick('news-h1','CRUCIBLE  /  Cinders throw hot slag. Change lanes, then close in.'),
  h2:tick('news-h2','BOILER 0  /  Out of order. Do not ask who ordered it.'),
  shop:tick('hint-shop','DIAL REPAIRS is right here, under the FM sign. Hold UP at the door.'),
  yard:tick('hint-yard','YARD 9 is the locked door between the containers. Hold UP to use the pass.'),
  lost:tick('hint-lost','LOST VOICES is between the glass tanks. Hold UP to show the badge.')
 };

 // --- World 4: The Underline -------------------------------------------------------
 area('u0',27,'oa0','street','undertow',long([['um','right',.8],['uu','both',.5]],[['urm','both',.5],['hu','right',.8]]),({D,R,prop,exit,total})=>{
  exit('train-a','Night train','door','u1',150,'fuse');exit('train-b','Night train, rear','door','u1',total-60,'fuse');
  prop(262,216,'aid','barrel');prop(520,184,'meal');stand(D,'odile',total-112);
  R('level_start',not('under'),say('line-zero'),say(news.u0));
  R('level_start',all(has('fuse'),helped('dial')),say('train'));
  R('level_start',all(has('fuse'),no(helped('dial'))),msg('FUSE IN HAND   UP AT THE TRAIN'));
  R('level_start',all(yes('under'),not('fused')),msg('CLEAR THE PLATFORM'));
  R('level_start',null,set('under',1));
  R('npc_met',all(met('odile'),not('fused'),no(has('shopkey'))),gift('shopkey'),mark(500),sfx('signal'));
  R('npc_helped',met('odile'),open('train-a'),open('train-b'),sfx('signal'));
  R('level_complete',all(not('fused'),no(has('shopkey'))),msg('TALK TO ODILE'));
  R('level_complete',yes('fused'),msg('UP AT THE TRAIN'));
  R('exit_taken',null,mark(400));
 });
 area('u1',28,'u2','street','undertow',long([['gu','both',.6],['hu','right',.8]],[['uur','both',.4],['hgu','both',.7,'default',1]]),({R,prop,exit,deco,total})=>{
  prop(148,217,'aid','barrel');prop(442,184,'power');prop(566,211,'badge');deco('arrow',566,178);
  exit('up-cold','Stairs to Cold Storage','stairs','oa6',total-60,'badge',true);
  R('level_start',null,set('train',1),say(news.u1));
  R('item_taken',got('badge'),mark(800),sfx('signal'),say('badge'));
  R('level_complete',has('badge'),msg('UP: COLD STORAGE   RIGHT: GO ON'));
 });
 function boss(id,who,confront,part,{cue,calls,fast,meet}){return ({D,R,prop,total})=>{
  prop(118,157,'amp');prop(total-95,212,'meal','barrel');D.placed_items.push({id:'piece-aid',item:'aid',x:total-265,y:155});
  wave(D,'cue-'+id,id+'-1',cue,true);
  R('level_start',null,say(news[id]));
  R('boss_arrives',null,section('boss'),sfx('siren'),say(confront));
  R('boss_phase',phase(2),speed(114),send('cue-'+id),sfx('signal'),msg(calls[0]));
  R('boss_phase',phase(3),speed(fast),block('set_music_speed',{percent:108}),msg(calls[1]));
  meet(R);
  R('enemy_destroyed',is(who),block('set_music_speed',{percent:100}),section(part),gift('aid'),lives(1));
 }}
 area('u2',29,'h0','street','undertow',fight([['urg','both',.5],['uum','right',.5]],['L','right',0,'default',0,106,98]),boss('u2','conductor','lamp','undertow',{cue:['uu','both',.75],calls:['TICKETS PLEASE','END OF THE LINE'],fast:138,meet(R){
  // From the second phase on, another passenger gets on now and then.
  R('boss_phase',null,set('riders',1));
  R('every_second',all(yes('riders'),block('boss_on_screen'),block('cooldown',{seconds:11})),block('spawn_enemy',{type:'mute',count:1,from:'both'}));
  R('level_complete',null,set('riders',0),block('win_game'));
 }}));

 // --- World 5: The Heatworks -------------------------------------------------------
 area('h0',36,'oa3','arcade','furnace',long([['cm','right',.8],['cr','both',.5]],[['hcm','both',.7],['uc','both',.5]]),({D,R,prop,exit,total})=>{
  exit('lift-a','Boiler lift','stairs','h1',150,'fuel');exit('lift-b','Boiler lift, back','stairs','h1',total-60,'fuel');
  prop(230,216,'aid','barrel');prop(520,184,'meal');stand(D,'wren',total-112);
  R('level_start',not('works'),say('heat'),say(news.h0));
  R('level_start',has('fuel'),say('lift'));
  R('level_start',null,set('works',1));
  R('npc_met',all(met('wren'),not('fueled'),no(has('pass'))),gift('pass'),mark(500),sfx('signal'));
  R('npc_helped',met('wren'),open('lift-a'),open('lift-b'),sfx('signal'));
  R('level_complete',all(not('fueled'),no(has('pass'))),msg('TALK TO WREN'));
  R('level_complete',yes('fueled'),msg('UP AT THE LIFT'));
  R('exit_taken',null,mark(400));
 });
 area('h1',37,'h2','arcade','furnace',long([['ccm','both',.6],['hr','right',.6]],[['huc','both',.5],['rrc','both',.5]]),({R,prop})=>{
  prop(148,160,'aid','barrel');prop(466,184,'power');prop(690,212,'meal','barrel');
  R('level_start',null,say(news.h1));
 });
 area('h2',38,'oa9','arcade','furnace',fight([['chr','both',.6],['cum','right',.6]],['T','left',0,'default',0,104,100]),boss('h2','stoker','shovel','furnace',{cue:['cc','both',.75],calls:['MORE COAL','OVERHEAT   FINISH IT'],fast:134,meet(R){
  // The last phase burns. It never takes the last of the player's health.
  R('boss_phase',phase(3),set('burning',1),block('drop_powerup',{kind:'meal'}));
  R('every_second',all(yes('burning'),block('boss_on_screen'),block('cooldown',{seconds:3}),no(block('health_at_most',{percent:20}))),block('add_health',{amount:-3}));
  R('level_complete',null,set('burning',0),say('lit'),block('win_game'));
 }}));

 // --- The rooms -------------------------------------------------------------------
 area('r0',3,'u0','street','street',room(['um','right',.7],['uur','both',.6]),({D,R,prop})=>{
  prop(330,166,'power');prop(96,212,'meal','barrel');stand(D,'dial',262);
  R('level_start',not('fused'),say('dial-in'));
  R('segment_started',not('fused'),msg('PROTECT DIAL'));
  R('level_complete',not('fused'),msg('TALK TO DIAL'));
  R('npc_helped',met('dial'),set('fused',1),lives(1),mark(1500),sfx('signal'));
  // Nobody gets stuck without him, but there is no extra life.
  R('npc_lost',all(met('dial'),not('fused')),gift('fuse'),take('shopkey'),set('fused',1),msg('HE LEFT YOU THE FUSE'));
 });
 area('r1',12,'h0','harbor','docks',room(['hc','right',.9],['chc','both',.9]),({R,prop})=>{
  prop(330,166,'life');prop(96,212,'meal','barrel');
  R('level_start',not('fueled'),say('yard-in'));
  R('wave_destroyed',all(iswave('r1-0-1'),not('fueled')),gift('fuel'),take('pass'),set('fueled',1),mark(1500),sfx('signal'),say('yard-out'));
 });
 area('r2',21,'u2','arcade','vault',room(['gum','both',.6],['rur','both',.5]),({R,prop})=>{
  prop(330,166,'amp');prop(96,212,'meal','barrel');
  R('level_start',not('sung'),say('letters'));
  R('wave_destroyed',all(iswave('r2-0-1'),not('sung')),gift('lullaby'),take('badge'),set('sung',1),lives(1),mark(3000),sfx('signal'),say('mum'));
 });

 npc('odile','Odile',{talk:'odile',wants:'fuse'});
 npc('dial','Dial',{talk:'dial-safe',wants:'shopkey',thanks:'dial-out',reward:'fuse',health:70,hunted:true});
 npc('wren','Wren',{talk:'wren',wants:'fuel'});

 // --- What changes in the first worlds ----------------------------------------------
 // Each has a locked door from the start, and stairs down that open once Kit has
 // come up them, so that nobody who walks past the door has to play a world again.
 function returns({main,detour,door,back,to,when,todo,words,hint,guards,skipped}){
  let D=level(main),total=D.segments.reduce((n,s)=>n+s.length,0);
  const R=(...r)=>rule(D.rules,...r);
  D.exits.push({look:'door',open:false,...door});
  D.exits.push({id:'down-a',name:back,look:'stairs_down',to,x:100,open:false},{id:'down-b',name:back,look:'stairs_down',to,x:total-112,open:false});
  R('level_start',when,open('down-a'),open('down-b'));
  // Whoever ran past the person with the key finds it here.
  if(skipped)R('level_start',all(when,not(skipped[0]),no(has(door.needs))),gift(door.needs),msg(skipped[1]));
  if(words)R('level_start',all(when,todo),say(words));
  if(guards){
   wave(D,'guards-'+main,D.segments[0].id,guards,true);
   R('segment_started',all(segment(D.segments[0].id),when,todo),send('guards-'+main));
  }
  R('segment_started',all(segment(D.segments[1].id),when,todo),say(hint));
  R('level_complete',when,msg('STAIRS DOWN TO GO BACK'));
  D=level(detour);
  D.exits.push({id:'down-a',name:back,look:'stairs_down',to,x:100,open:false});
  rule(D.rules,'level_start',when,open('down-a'),msg('WRONG WAY?  STAIRS DOWN'));
 }
 returns({main:'oa0',detour:'oa1',door:{id:'shop',name:'Dial Repairs',to:'r0',x:404,needs:'shopkey',keeps:true},back:'Down to Line 0',to:'u0',
  when:yes('under'),todo:all(not('fused'),has('shopkey')),words:'back-neon',hint:news.shop,guards:['uu','both',.6],skipped:['fused','ODILE LEFT A KEY FOR YOU']});
 returns({main:'oa3',detour:'oa4',door:{id:'yard',name:'Yard 9',look:'alley',to:'r1',x:668,needs:'pass',keeps:true},back:'Down to the Heatworks',to:'h0',
  when:yes('works'),todo:all(not('fueled'),has('pass')),words:'back-quay',hint:news.yard,guards:['cu','both',.6],skipped:['fueled','WREN LEFT A PASS FOR YOU']});
 returns({main:'oa6',detour:'oa7',door:{id:'letters',name:'Lost Voices',to:'r2',x:481,needs:'badge',keeps:true},back:'Down to Line 0',to:'u1',
  when:yes('train'),todo:all(not('sung'),has('badge')),words:'',hint:news.lost,guards:null});
};
