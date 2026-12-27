const {surface,sprite,mix,srand,ri,rand,pick}=require('./pixels.cjs');
const black='0b0b20',navy='15142f',pale='fff9da',sun='ffcc6d',red='ff4058',aqua='4ef9ed';
const palettes=[
 ['121441','a34487','ff8369','312954','171a3e','383659','5574a0',aqua,'ff3969'],
 ['301739','d94536','ffc054','692d43','241530','522938','a44b41','ffbd49','ff6540'],
 ['071c31','107272','8bfbb1','14394a','0e1835','153148','306371','67ffbf','c1fc6c'],
 ['3c245a','fd7170','ffdd91','914461','281637','493050','865066','ffdc83','ff576a'],
 // The two worlds in between: the dead line under the city, and the works that heat it.
 ['060a1f','10224f','2c5a94','132a55','0c1430','1d2a52','47659c','ffe24a','ff5fa8'],
 ['12060c','4a1020','c73a1c','3a1220','1c0d18','33242c','4f7f78','ffd24a','ff5a24']
];
const scenes=['Neon Row','The Night Market','Foreclosure','Breaker Quay','Dry Dock','The Tugboat','Cold Storage','The Copy Room','Glass Choir','Mast Garden','The Switchboard','Dawn Auction'];
function skyline(world,side){
 const a=surface(),{px:p,box:b,ln:l,oval:o,ring,poly:q,grad}=a;
 let [top,sky,low,far,shade,,slate,light,heat]=palettes[world];
 grad(0,84,top,sky,31);grad(84,58,sky,low,24);
 let mx=[194,218,156,98][world]+side*(world===3?35:-24), my=[58,67,60,54][world]+side*4, radius=[22,32,34,32][world]+side*4;
 for(let i=0;i<60;i++)p(ri(320),ri(80),pick([slate,sky,low,pale]));
 for(let i=radius+18;i>radius;i-=3)o(mx,my,i,i,light,20+(radius+18-i)*4);
 if(world===2){ring(mx,my,35,light,2);ring(mx,my,32,light);ring(mx,my,26,light);for(let i=-16;i<=16;i+=3){let v=ri(16)+3;b(mx+i,my-v,2,v*2,pale)}}
 else{
  o(mx,my,radius,radius,world===0?'ffdcc0':'ffefb0');
  if(world===0){for(let i=0;i<45;i++){let dx=ri(radius)-radius/2,dy=ri(radius)-radius/2;o(mx+dx,my+dy,1+ri(3),1,'ffbeac')}}
  else for(let j=2;j<radius;j+=4)b(mx-radius,my+j,radius*2,1+Math.floor(j/14),sky,190);
 }
 for(let i=0;i<45;i++){let x=ri(320),y=32+ri(61);b(x,y,ri(50)+6,ri(3)+1,pick([low,sky]),100);b(x+10,y-2,ri(30),1,low,95)}
 for(let layer=0;layer<3;layer++){
  let x=-ri(10);
  while(x<320){
   let w=7+ri(16)+layer*4,h=(world===1?10:21)+ri(world===1?21:48)+((side===2&&world===3)?-8:0), y=103+layer*11-h+12;
   if(Math.abs(x-mx)<radius+6)y+=18;
   let c=mix(far,shade,layer/2),edge=mix(c,low,.32);
   b(x,y,w,145-y,c);b(x+1,y+1,3,144-y,edge,90);b(x,y,w,1,edge);b(x+3,y-3,w-7,4,c);b(x+w-4,y-8,1,10,c);p(x+w-4,y-8,heat);
   for(let j=y+3;j<135;j+=4)for(let k=x+2;k<x+w-2;k+=4)if(ri(3))b(k,j,2,ri(3)?1:2,pick([edge,light,heat,edge]),100+ri(115));
   if(ri(3)===0)b(x+w-3,y+1,1,ri(18)+7,heat);
   x+=w+ri(3);
  }
 }
 if(world===1){grad(113,28,'f97937','5a2235',10);for(let i=0;i<220;i++)b(ri(320),113+ri(25),ri(25),1,pick([sun,shade,low]),128)}
 if(world===0||world===3){
  let x=[270,53,247][side],y=26;
  q([x-9,127,x-3,y+20,x+3,y+20,x+10,127],shade);l(x-4,y+29,x-8,125,heat);b(x-1,y-12,2,45,shade);p(x,y-13,pale);
  for(let i of [1,6,12,22]){o(x,y+i+10,11-i/3|0,3,shade);l(x-8+i/3,y+i+10,x+8-i/3,y+i+10,light)}
  for(let j=0;j<3;j++){let v=45+ri(30),u=ri(220);l(u,v,u+22,v,far);l(u+20,v-1,u+27,v-1,shade,2);p(u+21,v-1,pale)}
 }
 return a
}
// [param draw] puts something else on the wall than the streets of a world.
function facade(world,side,draw){
 const a=surface(),{box:b,px:p,oval:o,poly:q,ln:l,ring,label:t}=a;
 const [top,sky,low,far,shade,base,slate,light,heat]=palettes[world];
 function panel(x,y,w,h,c=base){b(x,y,w,h,black);b(x+1,y+1,w-2,h-2,c);b(x+1,y+1,w-2,1,slate);b(x+1,y+2,1,h-3,slate);b(x+2,y+h-3,w-3,2,shade);for(let i of [x+3,x+w-4])p(i,y+3,black)}
 function sign(x,y,msg,c,s=1,z=s){
  let w=(msg.length*6-1)*s+10,h=7*z+10;
  b(x-3,y-3,w+6,h+6,c,26);b(x-1,y-1,w+2,h+2,black);b(x,y,w,h,c);b(x+1,y+1,w-2,h-2,shade);b(x+2,y+2,w-4,h-4,black);
  t(x+6,y+6,msg,mix(c,black,.55),s,z);t(x+5,y+5,msg,c,s,z);l(x+2,y,x+8,y,pale);
 }
 function wire(x,y,w,d,c=black){for(let i=0;i<=w;i++)p(x+i,y+Math.sin(Math.PI*i/w)*d,c)}
 function fence(x,y,w){
  b(x,y,w,3,black);b(x,y,w,1,slate);b(x,y+13,w,2,black);
  for(let i=x;i<x+w;i+=19){b(i,y,3,139-y,black);b(i,y,1,139-y,slate)}
 }
 function hazard(x,y,w){b(x,y,w,5,black);for(let i=x+1;i<x+w-5;i+=8)l(i,y+4,i+4,y,sun,2)}
 function cab(x,y,w){panel(x,y,w,139-y);panel(x+2,y+3,w-4,21,shade);for(let i=0;i<3;i++){for(let j=0;j<3;j++)b(x+5+j*5,y+5+i*6,3,4,pick([heat,light,sun]))}b(x+4,y+26,w-8,4,black);b(x+w-7,y+24,3,1,red)}
 function stack(x,y,w,h,c){panel(x,y,w,h,c);for(let i=4;i<w-3;i+=5){b(x+i,y+3,2,h-6,black,100);b(x+i+2,y+3,1,h-6,slate)}b(x+4,y+5,9,5,low);b(x+4,y+6,7,1,base)}
 function crane(x,y,dir){
  q([x-12,134,x-4,y+19,x+4,y+19,x+12,134],shade);
  l(x,y,x,y+34,black,3);l(x-dir*20,y+23,x+dir*60,y+23,black,6);l(x,y,x+dir*56,y+20,black);l(x,y,x-dir*18,y+20,black);
  for(let j=0;j<10;j++)l(x+dir*(j*7-13),y+20,x+dir*(j*7-9),y+25,slate);
  panel(x-8,y+12,18,14);b(x-4,y+14,11,4,light);l(x+dir*44,y+25,x+dir*44,y+54,black);o(x+dir*44,y+55,3,3,black);b(x+dir*44-1,y+54,2,2,sun);
  l(x-4,y+29,x-12,133,heat);p(x,y-2,red)
 }
 if(draw)draw({a,panel,sign,wire,fence,hazard,cab,stack,crane,floorpipe,speaker});
 else if(world===0){
  let x=[0,196,16][side],w=[123,124,111][side];
  fence(0,115,320);
  panel(x,0,w,140);for(let i=0;i<3;i++){
   panel(x+4+i*37,2,36,45,shade);
   for(let j=0;j<4;j++){b(x+8+i*37+j*7,8,5,23,pick([slate,sky,base,heat]));b(x+8+i*37+j*7,18,5,1,black)}
   for(let j=0;j<4;j++)b(x+9+i*37,35+j*2,23,1,black)
  }
  for(let i of [45,73,132]){b(x-2,i,w+5,5,black);b(x-2,i,w+5,1,slate)}
  for(let i=0;i<4;i++){panel(x+3+i*27,79,28,54,shade);for(let j=0;j<8;j++)b(x+6+i*27,83+5*j,22,2,base)}
  if(side<2){
   for(let i=0;i<10;i++){let u=x+i*12;q([u+4,72,u+15,72,u+12,83,u,83],i%2?'9e2354':'ec4260');b(u,82,12,4,i%2?'741c43':'b62a53');b(u,85,11,1,sun)}
   for(let i=0;i<3;i++){b(x+10+35*i,87,27,19,heat);b(x+12+35*i,88,22,17,low);b(x+11+35*i,91,24,2,sun);for(let j=0;j<3;j++){let v=x+12+i*35+j*7;b(v,98,4,6,shade);b(v+1,96,2,6,shade)}}
   panel(x+4,106,w-8,24);b(x+2,106,w-4,2,light);for(let j=0;j<5;j++)b(x+6,111+4*j,w-11,1,black)
  }
  sign(x+5,47,['FM 89.1','NOODLES','PAY HERE'][side],light,2,2);
  let u=[290,17,273][side];
  b(u,0,9,139,black);b(u+2,0,2,137,base);l(u-9,38,u+24,38,black,3);b(u-8,40,28,2,light);
  for(let i of [21,25,30])wire(u>50?114:u+2,i,u>50?u-110:x-u,13+ri(10));
  if(side===0){sign(198,88,'RENT',heat,2,2);cab(263,98,22);cab(131,99,23)}
  if(side===1){for(let i=0;i<8;i++){let X=25+i*24,Y=36+Math.floor(Math.sin(i/8*Math.PI)*16);o(X,Y,6,9,black);o(X,Y,5,8,heat);b(X-2,Y-6,3,11,sun);b(X,Y+9,1,4,heat)}cab(46,97,24);sign(78,98,'HOT',heat,2,2)}
  if(side===2){sign(29,91,'PAST DUE',heat);for(let i=0;i<3;i++)stack(182+36*i,115,37,24,base);hazard(0,135,320)}
 }else if(world===1){
  crane([52,166,270][side],26+side*2,side===2?-1:1);crane([280,34,51][side],48,side===0?-1:1);
  let x=side===0?178:side===1?240:103;
  q([x-60,94,x+53,94,x+74,88,x+63,115,x-47,115],shade);l(x-54,101,x+65,101,heat,2);
  if(side===2){b(0,95,320,45,shade);panel(60,75,60,38);panel(65,64,50,12);for(let i=0;i<5;i++)b(69+i*9,67,7,6,light);b(127,57,15,38,shade);b(127,64,15,7,red);sign(184,103,'KEEL',light,2,2);hazard(0,132,142)}
  for(let i=0;i<3;i++)stack(x-45+i*27,80,27,15,pick([far,base,slate]));
  fence(0,122,320);for(let i=0;i<(side===2?1:2);i++){let u=(side===1?260:0)+i*54; stack(u,104,54,35,i?far:slate);if(!i)stack(u,71,54,33,base)}
  if(side!==2){let u=side===1?6:240;sign(u,94,side===1?'CUT 02':'PIER 7',light,2,2);hazard(u,127,76)}
  for(let x of [6,312]){for(let i=0;i<12;i++){let y=i*7;o(x,y,3,5,black);o(x,y,1,3,base);b(x-1,y+3,3,3,black)}}
 }else if(world===2){
  let count=[4,6,2][side];
  for(let i=0;i<count;i++){
   let x=Math.floor(320/count*i+160/count)-20, y=side===1?36:55;
   panel(x-2,y-13,45,145-y);b(x+1,y,38,120-y,black);b(x+4,y+2,32,119-y,far);
   for(let j=0;j<16;j++)b(x+3+j,y,1,121-y,light,100-j*6);
   b(x+6,y,2,120-y,light);b(x+33,y,2,120-y,light,125);
   let col=side===1&&i===3?heat:light;
   if(side!==1){o(x+20,y+14,6,7,shade);q([x+13,y+20,x+26,y+20,x+30,y+39,x+25,y+36,x+22,117,x+16,117,x+14,y+35,x+11,y+39],shade);b(x+18,y+14,7,2,col)}
   for(let j=0;j<18;j++){let d=1+ri(11);b(x+4+j*2,97-d,1,d*2,col,190)}
   for(let j=0;j<17;j++)p(x+5+ri(30),y+ri(115-y),pale);
   for(let j=y;j<120;j+=4)b(x+3,j,34,1,shade,80);
   panel(x-1,120,43,17);b(x+3,122,33,2,col);t(x+14,126,'0'+(i+1),light);l(x+3,0,x+3,y-13,black,6);l(x+4,0,x+4,y-13,light)
  }
  floorpipe(0,135,320);sign(side===2?123:9,side===2?110:36,['KEEP QUIET','DUPLICATE','CHOIR'][side],side===2?heat:light,side===2?2:1,2);
  if(side===2){for(let x of [15,295])for(let n=0;n<3;n++)speaker(x,65+n*25)}
 }else{
  fence(0,115,320);
  for(let i of [17,302]){b(i-5,0,11,139,shade);b(i-4,0,2,137,slate);b(i+3,0,1,139,light);for(let j=0;j<6;j++){b(i-9,j*21,19,4,black);b(i-8,j*21,17,1,heat)}}
  if(side===0){
   for(let u of [57,232]){l(u,37,u,132,black,4);for(let j=0;j<3;j++){let y=53+j*25;o(u,y,21,8,shade);o(u,y-1,20,6,slate);o(u,y-3,18,4,base);l(u,y-4,u+8,y-15,light);b(u+6,y-16,4,4,red)}}sign(112,103,'RELAY 4',light,2,2)
  }else if(side===1){for(let i=0;i<8;i++){let u=i*40;panel(u,56,40,82);for(let j=0;j<12;j++){b(u+4,62+j*6,32,4,black);for(let k=0;k<6;k++)b(u+6+k*5,63+j*6,3,1,pick([light,heat,shade,slate]))}}sign(93,39,'MASTER BUS',light,2,2)}
  else{
   for(let i of [50,270]){panel(i-20,42,40,97);for(let j=0;j<3;j++)speaker(i,61+j*30)}
   panel(96,114,128,26);sign(119,103,'ON AIR',heat,2,2);for(let j=0;j<38;j++){let d=ri(18)+2;b(86+j*4,99-d,2,d,light)}
   for(let i=0;i<3;i++)wire(17,12+i*3,285,22);
  }
 }
 function floorpipe(x,y,w){b(x,y,w,5,black);b(x,y,w,1,light)}
 function speaker(x,y){o(x,y,13,13,black);ring(x,y,11,slate);o(x,y,9,9,base);ring(x,y,7,shade);o(x,y,4,4,black);ring(x,y,3,light);b(x-2,y-1,3,1,heat)}
 floorpipe(0,137,320);return a;
}
function paving(world,side,front=false){
 let a=surface(),{px:p,box:b,ln:l,oval:o,poly:q,label:t}=a;
 const [top,sky,low,far,shade,base,slate,light,heat]=palettes[world];
 if(front){
  b(0,237,320,3,black);for(let i=0;i<8;i++){let x=i*40;b(x,235,36,2,shade);b(x,235,20,1,slate)}
  for(let x of [9,287]){q([x-10,240,x-5,219,x+12,219,x+20,240],black);b(x-5,218,17,2,base);b(x-4,221,15,2,heat);b(x-2,228,12,1,slate);l(x+6,231,x+17,238,shade,3)}
  return a;
 }
 a.grad(138,102,shade,base,10);b(0,139,320,3,black);b(0,142,320,1,slate);
 for(let i=0;i<8;i++){let x=i*40;b(x,144,36,2,slate);b(x,145,17,1,light,160)}
 for(let y of [151,165,184,209,234]){b(0,y,320,1,black,165);b(0,y+1,320,1,slate,125)}
 for(let i=-1;i<10;i++){l(i*40,146,i*50-40,235,shade);l(i*40+1,146,i*50-39,235,slate,1,83)}
 for(let j=0;j<360;j++){let x=ri(320),y=148+ri(84);b(x,y,ri(7)+1,1,pick([black,slate]),ri(90))}
 if(world!==1){
  for(let x of [36,92,190,258]){
   let c=x<67||x===190?light:heat;
   for(let i=0;i<105;i++){let y=ri(80);b(x+ri(27)-18+ri(9),148+y,1+ri(16),1,c,Math.max(14,86-y)+ri(24))}
  }
 }
 if([1,3,5].includes(world)){
  for(let y of [156,220]){b(0,y,320,4,black);b(0,y+1,320,1,slate);for(let i=0;i<16;i++)b(i*20,y,8,2,heat,140)}
 }
 if(world===1)for(let j=0;j<3;j++){let x=j*112;for(let i=0;i<7;i++)l(x+i*5,178,x+i*5+5,170,sun,2,100)}
 if(world===2){for(let j=0;j<10;j++){let d=ri(8);b(10+j*3,206-d,1,d*2,light,156)}}
 for(let i=0;i<16;i++)b(i*20,232,13,2,light,114);
 for(let x of [56,252]){b(x,210,29,8,black);for(let j=0;j<9;j++)b(x+1+j*3,211,1,6,slate)}
 return a
}
function build(){
 let sheet=surface(960,960);
 for(let i=0;i<12;i++){
  srand(i*733+238);let world=Math.floor(i/3),side=i%3;
  let sky=skyline(world,side),wall=facade(world,side),floor=paving(world,side),front=paving(world,side,true);
  sprite('oa-stage-'+i,scenes[i],[floor],{sky:[sky],wall:[wall],front:[front]},'stage');
  for(let a of [sky,wall,floor,front])sheet.paste(a,side*320,world*240);
 }
 sheet.png(require('node:os').tmpdir()+'/oa-city.png');
}
module.exports={scenes,build,skyline,facade,paving,palettes};
