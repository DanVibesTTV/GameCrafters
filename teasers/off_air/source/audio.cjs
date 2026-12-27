const fs=require('node:fs');
const orig=JSON.parse(fs.readFileSync(__dirname+'/../../../framework/audio/songs/megacity_theme_fast_edit.gwsong','utf8')), arrangement=require('./arrangement.json');
let song={...orig,title:'OFF AIR / Megacity Theme',song_id:'oa-megacity',author:'DanVibes / arranged by Claude',bpm:arrangement.bpm,patterns:[],sections:[]};
for(const section of arrangement.sections){
 let order=[];
 for(const [i,{p,from=0,rows=64,mute=[],octave={}}] of section.slices.entries()){
  const cells=orig.patterns[p].cells.slice(from,from+rows).map((row,r)=>row.map((cell,c)=>{
   if(mute.includes(c))return [r===0?-1:0,0,'',0];
   let [note,...other]=cell;
   return [note>0?note+(octave[c]||0)*12:note,...other]
  }));
  order.push(song.patterns.length);
  song.patterns.push({name:section.name+' '+(i+1),cells})
 }
 song.sections.push({name:section.name,next:section.next,order})
}
const sounds={},soundset={moments:{},background:'',ship:'',enemies:{}};
function fx(id,title,wave,pitch,pitch_end,noise,volume,slide,hold,fade,opt={}){
 const sound_id='oa-'+id.replaceAll('_','-');
 sounds[sound_id]={format:'gamecrafters.sound',format_version:1,sound_id,title,author:'GameCrafters',wave,loop:false,pitch,pitch_end,volume,noise,slide,hold,fade,attack:.002,bright:.9,bright_end:.24,vary:1.6,swell:0,swell_speed:2,jump:0,jump_at:.07,wobble:0,wobble_speed:6,...opt};
 if(!['wire','signal','siren'].includes(id))soundset.moments[id]=sound_id
}
fx('swing','Air slash','sine',78,43,.9,.20,.09,.01,.095);
fx('hit','Cracked visor','triangle',72,29,.46,.59,.049,.015,.11);
fx('heavy_hit','Steel toe','sine',70,23,.4,.73,.079,.03,.18,{jump:-6,jump_at:.06});
fx('jump','Spring step','triangle',47,77,.18,.24,.14,.02,.14);
fx('special','Radio sweep','saw',85,33,.28,.36,.33,.09,.29,{wobble:5,wobble_speed:21});
fx('grab','Latch','pulse25',55,31,.31,.29,.05,.024,.08);
fx('throw','Sling','sine',53,77,.85,.39,.19,.04,.22);
fx('enemy_attack','Whip','sine',67,36,.88,.25,.12,.02,.12);
fx('enemy_down','Concrete','triangle',50,21,.56,.52,.06,.02,.14);
fx('enemy_destroyed','Meter tripped','saw',63,30,.38,.26,.16,.03,.21);
fx('boss_destroyed','Mains failure','triangle',66,22,.58,.63,.54,.08,.68,{swell:.38,swell_speed:11});
fx('prop_hit','Knock','square',59,38,.44,.28,.05,.01,.06);
fx('prop_broken','Splinters','saw',77,41,.82,.41,.13,.025,.25,{swell:.56,swell_speed:22});
fx('player_hit','Feedback','saw',52,26,.42,.4,.21,.03,.18);
fx('life_lost','Carrier lost','triangle',70,34,.18,.35,.4,.14,.36,{wobble:3,wobble_speed:15});
fx('powerup','Lock acquired','sine',76,80,.035,.43,.045,.086,.16,{jump:12,vary:0});
fx('go','Lift bell','triangle',69,69,.04,.30,.02,.082,.20,{jump:7,vary:0});
fx('enemy_healed','Charge','sine',53,67,.12,.22,.11,.08,.11);
fx('wire','Pilot tone','sine',30,30,.37,.036,.3,1.3,.28,{loop:true,swell:.42,swell_speed:2.2,bright:.36});
fx('signal','Broadcast ident','pulse12',72,72,.19,.25,.12,.09,.17,{jump:12,vary:0});
fx('siren','Auction alarm','saw',57,74,.07,.17,.34,.15,.37,{wobble:1.7,wobble_speed:9});
soundset.background='oa-wire';
module.exports={song,sounds,soundset}
