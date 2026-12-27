// The places added for the teaser: The Underline, The Heatworks, and three
// rooms behind locked doors in the first three worlds.
const {surface,sprite,mix,srand,ri,rand,pick}=require('./pixels.cjs');
const {facade,paving,skyline,palettes}=require('./city.cjs');
const black='0b0b20',pale='fff9da';

// --- The Underline ---------------------------------------------------------------
function tunnel(side){
 const a=surface(),{px:p,box:b,ln:l,oval:o,ring,grad}=a,[top,sky,low,far,shade,base,slate,light,heat]=palettes[4];a.blend=true;
 grad(0,140,top,sky,24);
 for(let y=6;y<138;y+=6)for(let x=-(y%12?5:0);x<320;x+=10){let c=mix(far,sky,rand());b(x,y,9,5,c,150);if(ri(9)===0)b(x,y,9,1,slate,150)}
 if(side===1){ // the flooded tube, ring after ring
  for(let r=120;r>24;r-=12){o(160,84,r+3,r-6,black);o(160,84,r,r-9,mix(shade,sky,1-r/130));ring(160,84,r-5,mix(slate,shade,r/150),1,190)}
  o(160,84,21,14,low);o(160,84,13,8,light);o(160,84,6,4,pale);
  grad(112,28,low,shade,9);for(let i=0;i<190;i++)b(ri(320),113+ri(25),ri(24)+2,1,pick([slate,low,light,shade]),130);
 }else if(side===2){ // the station clock
  const x=208,y=60;for(let i=44;i>38;i--)o(x,y,i,i,i>41?black:slate);o(x,y,37,37,'fff3b8');ring(x,y,32,light,1);
  for(let i=0;i<12;i++){let t=i*Math.PI/6;b(x+Math.cos(t)*30-1,y+Math.sin(t)*30-1,3,3,black)}
  l(x,y,x-1,y-25,black,3);l(x,y,x-17,y-9,black,3);o(x,y,3,3,heat);
  for(let i=0;i<4;i++){let u=10+i*40;b(u,20,26,118,shade);b(u+2,22,22,100,far);b(u+4,24,18,70,sky);for(let j=0;j<9;j++)b(u+4,24+j*8,18,1,shade)}
 }else{ // a train that has waited for years
  const x=206,y=86;for(let r=62;r>50;r-=2)o(x,y,r,r,r%4?black:slate);o(x,y,49,49,'04060f');
  b(x-32,y-26,64,78,black);b(x-30,y-24,60,74,base);b(x-30,y-24,60,3,slate);b(x-24,y-15,48,25,black);b(x-22,y-13,44,21,low);l(x-18,y+6,x-4,y-12,pale,2,130);
  for(let s of [-20,20]){for(let r=15;r>5;r-=2)o(x+s,y+24,r,r,light,22);o(x+s,y+24,5,5,light);o(x+s,y+24,3,3,pale)}
  b(x-11,y+17,22,11,black);b(x-9,y+19,18,7,heat);a.label(x-8,y+19,'000',pale);
 }
 return a
}
function platform(side){return ({a,panel,sign,wire,floorpipe})=>{
 const {box:b,px:p,ln:l,oval:o,ring}=a,[top,sky,low,far,shade,base,slate,light,heat]=palettes[4];
 const pillar=x=>{b(x,0,24,139,black);b(x+2,0,20,139,base);b(x+3,0,3,139,slate);b(x+18,0,3,139,shade);b(x-4,0,32,9,black);b(x-3,1,30,5,slate);b(x-4,127,32,12,black);b(x-3,128,30,4,slate);for(let y=22;y<120;y+=16)b(x+2,y,20,1,black)};
 const lamp=(x,y)=>{b(x-13,y,26,4,black);b(x-12,y+3,24,2,light);for(let i=0;i<20;i++)b(x-12-i,y+5+i*2,24+2*i,2,light,34-i)};
 b(0,0,320,8,black);b(0,8,320,1,slate);for(let i=0;i<3;i++)wire(0,10+i*4,320,5+i*3);
 if(side===0){
  pillar(4);pillar(112);pillar(288);lamp(74,20);
  sign(34,42,'LINE 0',light,2,2);b(40,72,58,30,black);b(42,74,54,26,shade);l(46,92,60,80,heat,2);l(60,80,90,80,heat,2);l(48,82,70,95,light,2);l(70,95,92,95,light,2);for(let [x,y] of [[46,92],[60,80],[70,95],[90,80]])o(x,y,2,2,pale);
  b(38,116,62,5,black);b(39,116,60,2,slate);for(let x of [44,90])b(x,121,4,18,black);
 }else if(side===1){
  b(0,34,250,4,black);b(8,38,236,96,black);b(10,40,232,90,base);b(10,40,232,4,slate);b(10,104,232,5,light);b(10,111,232,2,heat);
  for(let i=0;i<6;i++){let x=20+i*37;if(i===2||i===5){b(x,50,28,76,black);b(x+2,52,11,72,far);b(x+15,52,11,72,far);b(x+4,56,7,28,low);b(x+17,56,7,28,low);continue}
   b(x,52,30,36,black);b(x+2,54,26,32,pick([low,far]));l(x+5,82,x+17,56,pale,2,90);if(i%3===1){o(x+15,74,6,7,shade);b(x+7,80,17,6,shade)}}
  for(let i=0;i<26;i++){let x=12+ri(226);b(x,113+ri(6),1+ri(3),4+ri(14),sky)}
  pillar(276);sign(80,14,'NO SERVICE',heat,1,2);
 }else{
  b(6,14,142,42,black);b(8,16,138,38,shade);for(let i=0;i<4;i++){a.label(12,19+i*9,['0412 PIER 7','---- NEON R','---- SPIRE','---- HOME'][i],i?light:heat)}
  b(108,18,36,34,shade);for(let i=0;i<4;i++)a.label(112,19+i*9,['LATE','LOST','LOST','LOST'][i],i?heat:light);
  panel(256,48,58,91);b(262,56,46,34,black);b(264,58,42,30,light,210);o(285,76,6,7,shade);b(276,82,18,6,shade);sign(260,28,'TICKETS',light);
  for(let i=0;i<5;i++){let x=14+i*42;panel(x,100,16,39);b(x+3,104,10,4,i===2?light:heat);if(i<4){b(x+16,112,20,3,black);b(x+16,112,20,1,pale);b(x+16,122,16,3,black)}}
 }
 floorpipe(0,137,320)
}}

// --- The Heatworks ---------------------------------------------------------------
function furnace(side){
 const a=surface(),{px:p,box:b,ln:l,oval:o,ring,grad,poly:q}=a,[top,sky,low,far,shade,base,slate,light,heat]=palettes[5];a.blend=true;
 grad(0,140,top,sky,22);
 for(let i=0;i<9;i++){let x=i*37-8,w=12+ri(10);b(x,0,w,140,mix(shade,far,rand()));b(x+1,0,2,140,mix(far,low,.35),130);for(let y=ri(20);y<140;y+=26)b(x-2,y,w+4,4,shade)}
 if(side===1){ // iron poured from the dark
  for(let [x,w,y] of [[60,9,28],[214,13,12],[286,6,44]]){
   for(let i=12;i>0;i-=2)b(x-i,y,w+2*i,112,heat,15);
   b(x,y,w,112,heat);b(x+2,y,w-4,112,light);b(x+(w>>1),y,2,112,pale);
   q([x-20,y-16,x+w+20,y-16,x+w+10,y+5,x-10,y+5],black);q([x-17,y-14,x+w+17,y-14,x+w+8,y+2,x-8,y+2],base);b(x-15,y-14,w+30,2,light);
  }
  grad(120,20,heat,'6b1c1c',8);for(let i=0;i<120;i++)b(ri(320),121+ri(18),ri(18)+2,1,pick([light,heat,shade]),170);
 }else{
  const x=side?160:212,y=side?66:62,r=side?56:44;
  for(let i=r+20;i>r;i-=3)o(x,y,i,i,heat,14+(r+20-i)*2);
  o(x,y,r+5,r+5,black);o(x,y,r+3,r+3,slate);o(x,y,r,r,black);o(x,y,r-3,r-3,heat);o(x,y+6,r-11,r-13,light);o(x,y+13,r-22,r-25,pale);
  for(let i=0;i<70;i++){let u=x-r+8+ri(2*r-16),v=y+ri(r-12);if(Math.hypot(u-x,v-y)<r-8)l(u,v,u+ri(5)-2,v-6-ri(12),pick([light,heat,low]),1,200)}
  if(side){for(let i=0;i<16;i++){let t=i*Math.PI/8;o(x+Math.cos(t)*(r+1),y+Math.sin(t)*(r+1),2,2,pale)}l(x-r,y,x+r,y,black,6);l(x,y-r,x,y+r,black,6)}
  else for(let i=-3;i<=3;i++){let d=Math.round(Math.sqrt(r*r-(i*12)**2));b(x+i*12-2,y-d,4,2*d,black);b(x+i*12-2,y-d,1,2*d,low)}
 }
 for(let i=0;i<70;i++)p(ri(320),ri(138),pick([heat,light,low]));
 return a
}
function works(side){return ({a,panel,sign,hazard,floorpipe,wire})=>{
 const {box:b,px:p,ln:l,oval:o,ring,poly:q}=a,[top,sky,low,far,shade,base,slate,light,heat]=palettes[5];
 const verdigris='2c4a48';
 const pipe=(x,y,w,h=9)=>{b(x,y,w,h+2,black);b(x,y+1,w,h,verdigris);b(x,y+2,w,2,slate);b(x,y+h-1,w,2,'1b2e30');for(let i=x+18;i<x+w;i+=46){b(i,y-2,6,h+6,black);b(i+1,y-1,4,h+4,slate)}};
 const post=(x,y,h)=>{b(x,y,11,h,black);b(x+1,y,9,h,verdigris);b(x+2,y,2,h,slate);for(let i=y+8;i<y+h;i+=30){b(x-2,i,15,5,black);b(x-1,i+1,13,3,slate)}};
 const valve=(x,y,c=heat)=>{ring(x,y,9,black,4);ring(x,y,9,c,2);l(x-8,y,x+8,y,c,2);l(x,y-8,x,y+8,c,2);o(x,y,2,2,pale)};
 const gauge=(x,y,t)=>{o(x,y,10,10,black);o(x,y,8,8,pale);ring(x,y,8,slate);l(x,y,x+Math.cos(t)*6,y+Math.sin(t)*6,heat,2);p(x,y,black)};
 if(side===0){
  post(14,0,139);post(296,0,139);pipe(0,18,320,11);pipe(0,36,148);pipe(0,110,320,10);
  valve(50,42);valve(120,115,light);valve(262,115);gauge(86,24,-2.4);gauge(276,24,-.4);
  sign(34,62,'HEAT',heat,3,3);b(36,97,66,6,black);a.label(38,98,'IS NOT FREE',light);
  for(let i=0;i<4;i++)b(128+i*3,40,2,70,black);
 }else if(side===1){
  pipe(0,8,320,8);for(let x of [120,168]){l(x,16,x,60,black,3);l(x,16,x,60,slate);q([x-17,60,x+17,60,x+12,84,x-12,84],black);q([x-15,62,x+15,62,x+10,82,x-10,82],base);b(x-13,62,26,3,light);b(x-11,65,22,2,heat)}
  b(0,112,320,8,black);b(0,113,320,2,slate);for(let i=0;i<16;i++)o(8+i*20,124,5,5,i%2?slate:base);
  for(let i=0;i<6;i++){let x=10+i*54;b(x,100,28,12,black);b(x+2,102,24,9,i%2?heat:light);b(x+3,102,20,2,pale)}
  post(2,0,112);post(306,0,112);sign(92,90,'CRUCIBLE',light,1,2);
 }else{
  for(let x of [4,248]){panel(x,30,68,109);o(x+34,64,22,22,black);o(x+34,64,20,20,slate);o(x+34,64,16,16,black);for(let i=-2;i<3;i++)b(x+33+i*6,52,3,24,heat);gauge(x+18,100,-1);gauge(x+48,100,-2.6);b(x+10,116,48,16,black);for(let i=0;i<8;i++)b(x+12+i*6,118,3,12,pick([heat,light]))}
  pipe(0,12,320,10);sign(106,108,'BOILER 0',light,2,2);hazard(72,132,176)
 }
 floorpipe(0,137,320)
}}

// --- Behind the locked doors -------------------------------------------------------
function shop({a,panel,sign,floorpipe}){
 const {box:b,px:p,ln:l,oval:o,ring}=a,[top,sky,low,far,shade,base,slate,light,heat]=palettes[0];
 b(0,0,320,139,'24173a');for(let x=0;x<320;x+=16){b(x,0,1,139,black);b(x+1,0,1,139,'3a2856')}
 for(let y of [44,80]){b(0,y,320,5,black);b(0,y,320,1,low)}
 for(let r=0;r<2;r++){let x=5+r*9;while(x<300){let w=20+ri(22),h=16+ri(12),y=(r?80:44)-h;
  if(r===0&&x+w>92&&x<222){x=224;continue}
  panel(x,y,w,h,pick([base,far,'6b3a2c',shade]));ring(x+w-8,y+h/2,4,light);b(x+w-9,y+h/2-1,2,2,pale);for(let i=4;i<h-4;i+=3)b(x+4,y+i,w-18,1,black);if(ri(2))l(x+w-4,y,x+w+3,y-9,slate);p(x+4,y+h-3,ri(2)?heat:light);x+=w+3+ri(5)}}
 sign(98,14,'REPAIRS',light,2,2);
 b(40,106,190,6,black);b(40,106,190,2,low);for(let x of [48,216])b(x,112,7,27,black);
 for(let x of [58,106,150,190]){panel(x,92,26,14,pick([base,far]));o(x+8,99,4,4,light);b(x+15,96,7,2,heat)}
 l(268,139,268,84,black,3);l(268,84,248,72,black,3);b(236,68,18,7,heat);for(let i=0;i<30;i++)b(236-i,75+i,18+2*i,1,'ffcc6d',52-i);
 floorpipe(0,137,320)
}
function yard({a,panel,sign,hazard,fence,floorpipe,crane}){
 const {box:b,oval:o,ln:l,ring}=a,[top,sky,low,far,shade,base,slate,light,heat]=palettes[1];
 crane(166,20,1);
 for(let x of [2,218]){b(x+2,48,96,91,black);b(x+4,50,92,89,base);for(let i=0;i<92;i++)b(x+4+i,50,1,88,i<26?slate:i>66?shade:base,150);o(x+50,48,47,9,black);o(x+50,47,45,7,slate);for(let y of [72,104]){b(x+3,y,94,3,black);b(x+3,y,94,1,slate)}l(x+86,48,x+86,138,black,2);for(let y=54;y<138;y+=6)b(x+80,y,7,1,black);
  ring(x+38,90,11,heat,3);b(x+36,84,5,12,light)}
 fence(100,116,118);sign(114,86,'YARD 9',light,2,2);hazard(100,132,118);floorpipe(0,137,320)
}
function letters({a,panel,sign,floorpipe}){
 const {box:b,px:p,ln:l,oval:o}=a,[top,sky,low,far,shade,base,slate,light,heat]=palettes[2];
 for(let i=0;i<16;i++)for(let j=0;j<7;j++){let x=i*20,y=j*19+2;b(x,y,20,19,black);b(x+1,y+1,18,17,ri(3)?base:far);b(x+3,y+3,14,9,black);
  if(ri(4)){b(x+4,y+4,12,7,pick([slate,base,light,'d9e8c8','ff8b7a']));o(x+7,y+7,1,1,black);o(x+13,y+7,1,1,black)}b(x+6,y+14,8,2,ri(6)?slate:heat)}
 sign(110,44,'LOST',light,3,3);
 l(296,0,280,139,black,3);l(312,0,300,139,black,3);for(let y=8;y<136;y+=10)l(295-y*.115,y,311-y*.09,y,slate,2);
 b(24,112,70,27,black);b(26,114,66,25,base);b(26,114,66,2,light);b(34,104,20,8,'d9e8c8');b(58,101,14,11,heat);floorpipe(0,137,320)
}

const places={
 u0:['Ghost Platform',4,0],u1:['The Undertow',4,1],u2:['Last Stop',4,2],
 h0:['Valve Row',5,0],h1:['The Crucible',5,1],h2:['Boiler Zero',5,2],
 r0:['Dial Repairs',0,0,shop],r1:['Yard 9',1,0,yard],r2:['Lost Voices',2,0,letters]
};
function build(){
 const sheet=surface(960,720);
 Object.entries(places).forEach(([id,[name,world,side,room]],i)=>{
  srand(i*911+4021);
  const back=world===4?tunnel(side):world===5?furnace(side):skyline(world,side);
  const wall=facade(world,side,kit=>{kit.a.blend=true;(room||(world===4?platform(side):works(side)))(kit)});
  const floor=paving(world,side),front=paving(world,side,true);
  sprite('oa-stage-'+id,name,[floor],{sky:[back],wall:[wall],front:[front]},'stage');
  for(let l of [back,wall,floor,front])sheet.paste(l,(i%3)*320,Math.floor(i/3)*240)
 });
 sheet.png(require('node:os').tmpdir()+'/oa-under.png')
}
module.exports={places,build};
