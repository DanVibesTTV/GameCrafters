const {surface,sprite,ri,srand}=require('./pixels.cjs');
const ink='0c0b21',paper='ffefc6',lime='baff68',gold='ffcd68',mint='5dffea',pink='ff4763';
function animate(id,title,w,h,n,fn,fps=6){
 let frames=Array.from({length:n},(_,i)=>{let a=surface(w,h);fn(a,i);return a});
 sprite('oa-'+id,title,frames,{},'ship',fps)
}
// What the quests in the new worlds are about.
function quests(){
 const blue='3350a8',sky='86a8f0',green='5f8a50',rust='8f4326',steel='8fa3bd';
 animate('shopkey','Shop key',16,18,2,({box:b,ring,oval:o},f)=>{o(6,5,5,5,ink);o(6,5,4,4,gold);o(6,5,2,2,ink);b(4,9,4,8,ink);b(5,9,2,7,gold);b(7,11,4,3,ink);b(7,12,3,1,gold);b(7,14,4,3,ink);b(7,15,3,1,gold);b(10,6,5,6,ink);b(11,7,3,4,f?lime:green)});
 animate('fuse','Train fuse',18,14,2,({box:b,ln:l},f)=>{b(0,2,18,11,ink);b(1,3,4,9,steel);b(13,3,4,9,steel);b(1,3,4,2,paper);b(13,3,4,2,paper);b(5,4,8,7,blue);b(5,4,8,2,sky);l(5,8,8,6,f?gold:paper);l(8,6,9,9,f?gold:paper);l(9,9,12,7,f?gold:paper)});
 animate('pass','Dock pass',18,15,2,({box:b,oval:o,ln:l},f)=>{l(6,0,9,3,pink);l(12,0,9,3,pink);b(0,2,18,13,ink);b(1,3,16,11,gold);b(2,4,6,7,ink);o(5,6,1,1,paper);b(3,8,5,3,rust);b(9,5,7,2,ink);b(9,8,5,1,rust);b(2,12,14,1,f?paper:rust)});
 animate('fuel','Fuel cell',16,18,3,({box:b},f)=>{b(4,0,8,3,ink);b(5,1,6,2,steel);b(1,2,14,16,ink);b(2,3,12,14,rust);b(2,3,3,14,'d9803a');b(5,6,7,9,ink);b(6,7,5,7,pink);b(6,14-[3,5,6][f],5,[3,5,6][f],gold);b(3,16,10,1,ink)});
 animate('badge','Choir badge',16,17,2,({box:b,oval:o,ring},f)=>{o(8,8,7,8,ink);o(8,8,6,7,'25a393');ring(8,8,4,f?paper:lime);b(7,5,3,7,ink);b(8,4,1,9,paper);b(5,7,1,3,paper);b(11,7,1,3,paper)});
 animate('lullaby',"Mum's tape",20,16,4,({box:b,oval:o,px:p},f)=>{b(1,2,18,13,ink);b(2,3,16,11,'c77dff');b(3,4,14,7,ink);for(let x of [6,13]){o(x,7,2,2,paper);b(x,7,1,1,ink);p(x+[1,0,-1,0][f],7+[0,1,0,-1][f],pink)}b(5,12,10,2,paper);b(6,12,2,1,pink);b(9,12,2,1,pink)});
}
// Empty boards for the level codes, one for each world. The game writes on them
// (teasers/off_air/code_board.gd): two rows of three characters from 7, 14.
function boards(){
 const looks=[['1a2c4c','58fce9','274a70'],['3a2a1c','ffcc6d','6b4a2a'],['0e3440','baff68','1f5a63'],['1d3a36','fff3d3','8f6a3c'],['33242c','ffd24a','8f4326'],['3a1636','ff6f86','7c2f5c']];
 looks.forEach(([back,light,edge],k)=>animate('code-'+k,'Level code board '+(k+1),50,52,2,({box:b,ln:l,label:t},f)=>{
  l(12,0,18,4,ink,2);l(37,0,31,4,ink,2);
  b(0,3,50,49,ink);b(1,4,48,47,edge);b(3,12,44,37,ink);b(4,13,42,35,back);b(1,4,48,1,light,150);
  t(8,5,'CODE',ink);t(7,4,'CODE',paper);b(37,6,6,4,ink);b(38,7,4,2,f?light:edge);
  for(const [x,y] of [[2,49],[47,49]])b(x,y,1,1,light);
  if(k===3)b(29,50,12,2,paper);
 },2))
}
function build(){
 boards();
 [pink,gold,lime,mint].forEach((col,k)=>{
  animate('reel'+k,['Rent','Cargo','Choir','Master'][k]+' tape',20,16,4,({box:b,oval:o,px:p},f)=>{
   b(1,2,18,13,ink);b(2,3,16,11,col);b(3,4,14,7,ink);
   for(let x of [6,13]){o(x,7,2,2,paper);b(x,7,1,1,ink);p(x+[1,0,-1,0][f],7+[0,1,0,-1][f],col)}
   b(6,12,8,2,ink);b(7,13,6,1,paper);b(3+3*f,2,4,1,paper);p(18,1,paper);
  });
 });
 animate('aid','Throat drops',16,18,2,({box:b},f)=>{b(3,3,10,14,ink);b(2,6,12,9,ink);b(4,5,8,10,'248e77');b(4,2,8,3,mint);b(6,7,3,7,paper);b(4,9,7,3,paper);b(4,5,8,1,f?paper:mint)});
 animate('amp','Overdrive cell',16,18,2,({box:b,poly:q},f)=>{b(2,2,12,15,ink);b(4,4,8,11,'85285a');b(5,1,6,2,gold);q([8,3,12,3,9,8,12,8,5,16,7,10,4,10],f?gold:paper)});
 animate('heart','Blank tape',18,17,2,({box:b,oval:o,poly:q},f)=>{o(5,6,5,5,ink);o(12,6,5,5,ink);q([0,7,17,7,9,17],ink);o(5,6,4,4,pink);o(12,6,4,4,pink);q([1,7,16,7,9,15],pink);b(3,4,4,2,paper);b(10,6,4,2,f?gold:paper);b(11,5,2,4,paper)});
 animate('rx','Nell on shortwave',32,32,1,({box:b,ln:l,oval:o,ring,poly:q})=>{
  b(1,2,30,29,ink);b(2,3,28,27,'20527a');ring(16,16,14,mint);
  o(15,14,8,10,ink);q([9,13,18,6,23,11,23,21,17,26,12,24],mint);
  q([6,19,7,8,15,3,23,7,25,11,18,8,10,18,9,26,6,27],'2c98b7');l(7,11,13,5,mint,2);
  l(16,14,21,13,ink);b(18,15,4,1,ink);b(18,16,2,1,paper);b(18,21,4,1,ink);
  b(8,13,6,8,ink);b(9,14,4,6,paper);l(10,19,16,25,ink,2);b(16,24,4,2,paper);
  for(let i=1;i<32;i+=3)b(1,i,30,1,'162757',90)
 });
 animate('live','Transmitter',36,27,4,({box:b,ln:l,oval:o},f)=>{
  b(0,5,36,22,ink);b(1,6,34,19,'263455');b(2,7,32,17,ink);l(9,5,3,0,ink);l(26,5,31,0,ink);
  for(let j=0;j<10;j++){let v=1+Math.round(Math.abs(Math.cos(f+j*1.6))*5);b(j*3+4,15-v,2,v*2,j===f+3?pink:mint)}
  b(4,24,4,1,pink);b(25,24,5,1,gold)
 },8);
 animate('arrow','Cache marker',18,17,4,({ln:l},f)=>{for(let i=0;i<2;i++){let y=1+i*6+[0,1,2,1][f];for(let [n,c] of [[4,ink],[2,i?paper:gold]]){l(2,y,8,y+5,c,n);l(8,y+5,14,y,c,n)}}});
 animate('rain','Acid rain',64,64,4,({ln:l},f)=>{srand(991);for(let i=0;i<15;i++){let x=(ri(64)+64-3*f)%64,y=(ri(64)+16*f)%64;l(x,y,x-1,y+5,'8ddafa',1,111)}},13);
 animate('steam','Pressure valve',28,52,4,({oval:o,box:b},f)=>{b(1,48,26,3,ink);b(3,47,22,1,paper);for(let i=0;i<9;i++){let h=(i*6+f*3)%48;o(13+Math.sin(h/7)*4,47-h,Math.floor(2+h/5),4+i%3,paper,105-h*2)}});
 animate('coil','Aerial beacon',18,25,4,({oval:o,box:b,ring},f)=>{b(6,8,6,17,ink);b(2,21,14,4,ink);o(9,8,5,5,ink);o(9,8,3,3,f===0?paper:pink);ring(9,8,5+f,pink,1,241-52*f)});
 animate('rail','Caution rail',54,23,2,({box:b,ln:l},f)=>{for(let x of [4,44]){b(x,1,6,22,ink);b(x+1,1,2,21,'3b3853');b(x,0,6,2,f?gold:pink)}b(0,3,54,10,ink);for(let i=0;i<6;i++)l(2+i*8,10,6+i*8,5,gold,3)});
}
module.exports={build,quests}
