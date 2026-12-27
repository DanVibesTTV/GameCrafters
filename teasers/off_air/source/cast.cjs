const {surface,sprite,sprites,mix}=require('./pixels.cjs');
const ink='0c0b21',deep='241733',white='fff4cf';
const cast={
 kit:['Kit Vale','e32d54','ff704b','ffe075','47fcf1','642355','f68e5d','ffce8b',0],
 meter:['Meter Man','24466b','2778a0','60c5da','ff3c64','11243e','384562','85dfe8',1],
 razor:['Razor','79135e','cc2775','ff7399','c6ff49','351654','f6b669','ffe5b0',2],
 glass:['Pitcher','1d525a','078d80','5ee39e','f4fc53','16354b','429690','f2d594',3],
 ram:['Loader','994133','dd662a','ffc347','66faff','462238','ae5444','f6b16e',4],
 clerk:['The Collector','5a2392','9c4dcc','db95fd','ff476c','3d1c5d','9b463e','f7aa6f',5],
 keel:['Keel','8c232e','d23436','ff7061','ffc94d','421936','96473c','d37959',6],
 choir:['The Choir','14565d','25a393','8aeec7','fffda5','172d46','aadadb','eafffc',7],
 nell:['Nell Vale','9876a7','e6b7b3','fff7db','fe3950','7b3561','fc9972','ffdb9a',8],
 conductor:['The Conductor','1b2a63','3350a8','86a8f0','ffe24a','101838','6d7fb0','c9d6f5',9],
 stoker:['The Stoker','5a2a20','8f4326','d9803a','ff5a24','2a1518','4f7f78','8fc4b4',10],
 mute:['Mute','3a3f63','656d9c','aab4dc','ff5fa8','1a1c38','8f97bb','dfe5f7',11],
 cinder:['Cinder','6b1f1a','a8361f','ef7a35','ffd24a','2c1216','7d3f2c','f0a25a',12],
 dial:['Dial','3d5a3a','5f8a50','a5cf7c','5dffea','2c3a2c','c98a62','f0bd8c',13],
 odile:['Odile','6a2f5c','a04a86','e08fc4','ffe24a','3a1c3a','b9795c','eab48c',14],
 wren:['Wren','8a5a14','c98a1c','ffcf4a','66faff','43301a','8a553a','c98a5e',15]
};
function cel(id,state='idle',f=0){
 const [name,sh,mid,hi,glow,dark,skin,lit,k]=cast[id],hero=k===0,heavy=[4,5,6,7,10].includes(k),boss=k>=5&&k<=10,queen=k===8;
 const art=surface(64,64),{box:b,ln:l,oval:o,px:p,poly:q,ring}=art;
 const walk=state==='walk',hit=f===1,att=['punch','kick','throw','special'].includes(state),swing=att&&hit,stun=state==='hurt',air=state==='jump'||state==='jump_kick',kick=(swing&&state==='kick')||state==='jump_kick',grip=state==='hold',rush=state==='punch'&&hit,win=state==='win',spin=state==='special'&&hit,low=state==='rise'&&f===0;
 if(state==='fall'){
  let a=cel(id,'hurt',1);
  for(let y=0;y<64;y++)for(let x=0;x<64;x++){
   let i=4*(x+y*64);if(!a.data[i+3])continue;
   let t=f===0?-.56:f===1?-1.17:-Math.PI/2,dx=x-32,dy=y-39;
   b(32+Math.cos(t)*dx-Math.sin(t)*dy,(f<2?36:50)+Math.sin(t)*dx+Math.cos(t)*dy,1.3,1.3,a.data.readUIntBE(i,3))
  }return art
 }
 const shift=walk?[0,1,0,-1][f]:0,bob=low?10:stun?2:walk?f%2:air?0:att?(swing?1:2):f%2;
 const hip=32+shift+(rush?3:stun?-3:0),y=40+bob-(boss?3:heavy?2:k===2||k===1?-1:0),wide=heavy?9:hero||queen?5:6;
 const x=hip+(rush?5:stun?-5:kick?-3:walk?3:spin?0:1),ch=y-(heavy?16:queen?17:13),head=x+(walk?2:stun?-2:1),hy=ch-8;
 function limb(x,y,u,v,r,c,light){l(x,y,u,v,ink,r+2);l(x,y,u,v,c,r);l(x-1,y-Math.floor(r/2)+1,u-1,v-Math.floor(r/2)+1,light,2)}
 const pants=hero?'233363':queen?'5d3552':mix(dark,ink,.18),edge=hero?'52678b':mix(mid,'6773b0',.29);
 function leg(front){
  let s=front?1:-1,step=walk?[9,0,-9,0][f]:10,up=walk&&((f===1&&front)||(f===3&&!front)),calm=k>=13,raised=kick&&front;
  let ax=hip+s*step+(att&&!front?-3:0),ay=60-(up?6:0),kx=hip+s*6+3,ky=y+10,r=heavy?8:6;
  if(calm){ax=hip+s*5;kx=hip+s*4+1}
  if(up){ax-=4;kx+=4;ky-=3}
  if(air){ax=hip+s*9-6;ay-=front?7:9;ky=y+(front?1:6);kx=hip+(front?9:-4)}
  if(low){kx=hip+s*10;ky=front?48:58;ax=hip+s*12}
  if(raised){ax=57;ay=ch+2;ky=y-7;kx=hip+12}
  if(spin&&!heavy&&!front){ax=9;ay=ch+4;kx=hip-11;ky=y-6}
  limb(hip+s*3,y,kx,ky,r,front?pants:deep,front?edge:dark);
  limb(kx,ky,ax,ay-2,r-1,front?pants:deep,front?edge:dark);
  b(kx-3,ky-3,6,4,ink);b(kx-2,ky-3,5,3,front?mid:sh);b(kx,ky-3,3,1,hi);
  if(raised){b(ax-2,ay-6,5,10,ink);b(ax-2,ay-4,4,7,mid);l(ax+2,ay-5,ax+2,ay+2,hi);return}
  b(ax-4,ay-4,8,7,ink);b(ax-3,ay-5,6,6,front?sh:dark);b(ax-3,ay-4,6,2,front?hi:mid);
  b(ax-3,ay,11,4,ink);b(ax-2,ay,8,2,front?mid:sh);b(ax-2,ay+2,9,1,front?hi:mid);b(ax+3,ay-1,3,1,lit);
 }
 if(queen||k===5||k===7||k===9){
  q([x-7,ch,x+7,ch,hip+13,57,hip,51,hip-7,59,hip-20,55],ink);
  q([x-6,ch,hip+1,y,hip-6,56,hip-17,54],sh);l(x-6,ch,hip-17,54,hi,2);l(x-4,ch+6,hip-12,54,mid,2);
 }
 if(queen||k===7){ring(x,hy-2,13,glow);ring(x,hy-2,11,hi);for(let i=-1;i<=1;i++)b(x+8*i,hy-16+2*Math.abs(i),1,6,hi)}
 if(hero||k===2){let end=x-(hero?16:12),tail=hy+3+(f%2?3:0);q([head-3,hy-3,end,tail-2,end-3,tail+6,end+4,tail+2,end+3,tail+6,head,hy+2],ink);q([head-3,hy-3,end,tail-1,end-1,tail+3,head,hy+1],hero?'7b3050':glow);l(head-4,hy-3,end,tail-1,hero?'da4251':white)}
 leg(false);leg(true);
 function arm(front){
  let s=front?-1:1,ax=x+s*wide,ay=ch+2,u=x+s*(wide+3),v=ch+10,dx=x+(front?2:12),dy=ch+(front?7:0),r=heavy?7:5;
  if(k>=13){u=x+s*(wide+2);v=ch+9;dx=x+s*(wide+1)+2;dy=ch+17}
  if(walk){dx=x+s*[9,-1,-8,2][f];dy=ch+10;u=(ax+dx)>>1;v=ch+7}
  if(stun){dx=x+s*13;dy=ch+12}
  if(air||kick){u=x+s*11;v=ch+6;dx=x+s*(wide+9);dy=ch+3}
  if(grip){u=x+5;v=ch+5;dx=x+14;dy=ch+(front?6:0)}
  if(att&&!swing){dx=x+(front?-9:9);dy=ch+(front?4:-5);u=ax-4;v=ay+6}
  if(rush&&front){u=x+7;v=ch;dx=58;dy=ch-2}
  if(spin){dx=front?55:9;dy=ch+2;u=front?x+10:x-12;v=ch+3}
  if(state==='throw'&&swing){u=x+5;v=ch-4;dx=x+15;dy=ch-10}
  if(win&&front){u=x-8;v=ch-7;dx=x-6;dy=hy-8+f}
  limb(ax,ay,u,v,r,front?sh:dark,front?hi:mid);
  limb(u,v,dx,dy,r-1,front?skin:sh,front?lit:mid);
  o(ax,ay,heavy?6:4,heavy?5:4,ink);o(ax,ay,heavy?5:3,heavy?4:3,front?mid:sh);b(ax-2,ay-3,5,1,hi);
  if(heavy){b(ax-5,ay-2,10,3,hi);b(ax-4,ay,8,2,sh);b(ax-1,ay,3,2,glow)}
  else if(front)b(ax-2,ay,4,1,glow);
  const size=heavy?5:3;
  o(dx,dy,size+1,size+1,ink);o(dx,dy,size,size,hero?'193858':dark);
  b(dx-size+1,dy-size,2*size-1,size,front?hi:mid);b(dx-size+1,dy-1,2*size-1,2,front?mid:sh);b(dx+size-1,dy-size+1,1,size,white);
  b(dx-size,dy+1,2*size,1,glow);p(dx+size,dy,glow);
  if(k===2&&front){l(dx,dy,dx+5,dy-9,ink,3);l(dx,dy,dx+5,dy-9,glow);l(dx+3,dy-4,dx+6,dy-9,white)}
  if(k===3&&front&&!swing){b(dx-2,dy-9,4,7,ink);b(dx-1,dy-9,2,6,glow);b(dx,dy-12,2,3,hi)}
  if(k===9&&front){l(dx-1,dy+2,dx+6,dy-13,ink,3);l(dx-1,dy+2,dx+6,dy-13,hi);b(dx+3,dy-19,8,8,ink);b(dx+4,dy-18,6,6,glow);b(dx+5,dy-17,3,3,white)}
  if(k===10&&front){l(dx-7,dy+9,dx+4,dy-10,ink,4);l(dx-7,dy+9,dx+4,dy-10,lit,2);q([dx,dy-10,dx+9,dy-8,dx+11,dy-17,dx+4,dy-20],ink);q([dx+2,dy-11,dx+8,dy-10,dx+9,dy-16,dx+5,dy-18],skin)}
  if(k===12&&front&&!swing){b(dx-3,dy-9,7,6,ink);b(dx-2,dy-8,5,4,glow);p(dx,dy-7,white)}
  if(rush&&front){l(dx-12,dy-5,dx-3,dy-5,glow);l(dx-8,dy+4,dx-2,dy+4,white)}
 }
 arm(false);
 q([x-wide-2,ch-2,x+wide,ch-2,x+wide+1,ch+5,hip+wide,y+3,hip-wide-2,y+3],ink);
 q([x-wide,ch-2,x+wide-1,ch,x+wide,ch+5,hip+wide-1,y,hip-wide,y],mid);
 q([x-wide,ch,x-2,ch+2,hip,y,hip-wide,y],sh);
 q([x-1,ch+1,x+wide-1,ch+3,hip+3,y,x-1,y],hero?'23325a':dark);
 l(x+wide-1,ch+1,hip+wide-2,y-2,hi,2);l(x-1,ch+1,hip+1,y-2,hi);
 b(hip-wide,y-1,wide*2,4,ink);b(hip-wide+1,y,wide*2-2,1,edge);b(hip+1,y-1,4,3,hi);b(hip+2,y,2,1,ink);
 if(k===7||k===9||heavy){for(let i=0;i<3;i++)b(x+1,ch+4+i*3,5-i,1,glow)}
 if(hero||queen||k===2||k===5||k>=13){
  o(head,hy,6,7,ink);o(head,hy,5,6,queen?hi:dark);
  b(head-1,hy-3,7,8,skin);b(head+1,hy-2,5,5,lit);b(head+5,hy,2,2,lit);b(head+2,hy+1,3,1,skin);
  l(head-3,hy-4,head+6,hy-4,queen?hi:dark,3);l(head+4,hy-4,head,hy-1,queen?hi:ink,2);
  l(head-4,hy-5,head+2,hy-6,queen?white:mid,2);b(head+2,hy-1,4,1,ink);b(head+3,hy,3,1,white);p(head+4,hy,ink);b(head+4,hy+3,2,1,ink);
  if(k===2||k===5)b(head,hy,7,2,glow);
  if(queen){b(head-5,hy-1,3,10,sh);b(head-4,hy-2,2,10,hi);b(head-1,hy+2,1,4,glow)}
  else if(k<13){b(head-5,hy-2,5,6,ink);b(head-4,hy-1,3,4,glow);p(head-3,hy,ink);l(head-3,hy-2,head-3,hy-5,hi)}
  // The people Kit meets: a wool cap and beard, a station cap with a scarf over the mouth, a hard hat.
  if(k===13){b(head-6,hy-7,12,5,ink);b(head-5,hy-7,10,3,mid);b(head-5,hy-4,11,2,hi);b(head-1,hy+3,8,5,ink);b(head,hy+3,6,4,'e9e2d0');b(head+1,hy-1,5,3,ink);b(head+2,hy,3,1,glow)}
  if(k===14){b(head-6,hy-8,12,4,ink);b(head-5,hy-7,10,3,sh);b(head-5,hy-5,13,2,ink);b(head-1,hy-7,3,2,glow);b(head-4,hy+2,11,6,ink);b(head-4,hy+3,10,4,hi);b(head-4,hy+4,10,1,mid);l(head-5,hy+5,head-10,hy+12,hi,3)}
  if(k===15){o(head,hy-4,7,5,ink);o(head,hy-5,6,4,hi);b(head-7,hy-3,16,2,ink);b(head-6,hy-4,14,1,lit);b(head+3,hy-7,4,3,ink);b(head+4,hy-6,3,2,glow)}
  if(hero){l(head-5,hy+5,head+6,hy+6,ink,3);l(head-4,hy+5,head+6,hy+6,hi,2);l(head-5,hy+6,head-12,hy+9,glow,2);l(head-12,hy+9,head-16,hy+7+f%2,glow)}
 }else{
  o(head,hy,7,7,ink);o(head,hy,6,6,sh);o(head+1,hy-2,5,4,mid);
  b(head-4,hy-5,8,2,hi);b(head-1,hy-6,5,1,hi);
  b(head-2,hy-2,10,5,ink);b(head-1,hy-1,8,2,glow);b(head+3,hy-1,3,1,white);
  b(head+1,hy+2,5,4,dark);for(let i=0;i<3;i++)b(head+1+2*i,hy+3,1,2,hi);
  b(head-6,hy-1,4,5,ink);b(head-5,hy,2,3,mid);
  if(k===1){b(head-6,hy-3,15,2,hi);b(head-6,hy-2,15,1,ink)}
  if(k===3){b(head-6,hy-9,3,7,ink);b(head-5,hy-9,1,6,glow)}
  if(k===9){b(head-7,hy-12,14,7,ink);b(head-6,hy-11,12,4,sh);b(head-6,hy-11,12,1,hi);b(head-7,hy-6,18,3,ink);b(head-6,hy-6,16,1,glow);b(head+1,hy-11,3,3,glow);b(head-1,hy-1,8,2,white)}
  if(k===10){b(head-1,hy-3,9,6,ink);for(let i of [0,4]){b(head+i,hy-2,3,3,glow);p(head+i+1,hy-2,white)}b(head+2,hy+2,6,5,ink);b(head+3,hy+3,4,3,skin);b(x-13,ch-13,6,16,ink);b(x-12,ch-12,4,14,skin);b(x-12,ch-10,1,12,lit);const h=f%2?7:4;q([x-14,ch-13,x-7,ch-13,x-10,ch-15-h],glow);q([x-12,ch-13,x-9,ch-13,x-11,ch-13-(h>>1)],'ffe9a0')}
  if(k===11){q([head-8,hy+7,head-7,hy-5,head,hy-11,head+6,hy-6,head+7,hy-3,head-1,hy-2,head-3,hy+8],ink);q([head-6,hy+5,head-5,hy-4,head,hy-9,head+4,hy-6,head-2,hy-3,head-4,hy+6],mid);l(head-5,hy-4,head,hy-9,hi);b(head,hy+2,7,4,white);l(head+2,hy+2,head+5,hy+5,glow);l(head+5,hy+2,head+2,hy+5,glow)}
  if(k===12){const h=f%2?9:6;q([head-6,hy-5,head+5,hy-5,head-3,hy-7-h],glow);q([head-3,hy-5,head+4,hy-5,head+2,hy-5-h],hi);q([head-3,hy-5,head+2,hy-5,head-1,hy-6-(h>>1)],white)}
  if(k===6){for(let s of [-1,1]){l(head+s*5,hy-2,head+s*10,hy-10,ink,4);l(head+s*5,hy-2,head+s*10,hy-10,hi,2)}}
 }
 arm(true);
 if(spin){for(let i=0;i<100;i++){let t=i*.055;let X=32+Math.cos(t)*29,Y=y-7+Math.sin(t)*9;b(X,Y,2,2,i%5?glow:white);if(i>25)p(X,Y+3,hi)}}
 return art
}
function build(){
 const sheet=surface(64*16,64*4);
 Object.keys(cast).forEach((id,i)=>{
  let states={},base;
  if(cast[id][8]>=13){ // they only stand there
   const still=[cel(id,'idle',0),cel(id,'idle',1)];
   sprite('oa-'+id,cast[id][0],still,{},'ship',2);sheet.paste(still[0],i*64,0);return
  }
  for(let [state,n] of Object.entries({idle:2,walk:4,punch:3,kick:3,throw:3,hold:2,special:3,jump:2,jump_kick:2,hurt:2,fall:3,rise:2,win:2})){
   const a=Array.from({length:n},(_,j)=>cel(id,state,j));
   if(state==='idle')base=a;else states[state]=a;
  }
  sprite('oa-'+id,cast[id][0],base,states,'fighter',8);
  [base[0],states.punch[1],states.kick[1],states.special[1]].forEach((a,j)=>sheet.paste(a,i*64,j*64));
 });
 sheet.png(require('node:os').tmpdir()+'/oa-cast.png',2);
}
module.exports={cast,cel,build};
