const z=require('node:zlib'), fs=require('node:fs');
const glyphs={
 A:'0e11111f111111',B:'1e11111e11111e',C:'0f10101010100f',D:'1e11111111111e',E:'1f10101e10101f',F:'1f10101e101010',G:'0f10101711110e',H:'1111111f111111',I:'0e04040404040e',J:'0702020212120c',K:'11121418141211',L:'1010101010101f',M:'111b1515111111',N:'11191915131311',O:'0e11111111110e',P:'1e11111e101010',Q:'0e11111115120d',R:'1e11111e141211',S:'0f10100e01011e',T:'1f040404040404',U:'1111111111110e',V:'11111111110a04',W:'1111111515150a',X:'11110a040a1111',Y:'11110a04040404',Z:'1f01020408101f',
 0:'0e11131519110e',1:'040c040404040e',2:'0e11010204081f',3:'1e01010601011e',4:'02060a121f0202',5:'1f101e0101011e',6:'0e10101e11110e',7:'1f010204040808',8:'0e11110e11110e',9:'0e11110f01010e','-':'0000001f000000','/':'01010204081010','.':'00000000000c0c',':':'00040400040400','+':'0004041f040400','>':'00100804081000',"'":'04040800000000','!':'04040404040004'
};
let seed=42;
const srand=n=>seed=n, rand=(n=1)=>(seed=(1664525*seed+1013904223)>>>0)/4294967296*n, ri=n=>Math.floor(rand(n)), pick=a=>a[ri(a.length)];
const col=c=>typeof c=='number'?c:parseInt(c,16);
function mix(c,d,t){c=col(c);d=col(d);let n=0;for(let i=0;i<24;i+=8)n|=Math.round(((c>>i)&255)*(1-t)+((d>>i)&255)*t)<<i;return n}
function surface(w=320,h=240){
 const data=Buffer.alloc(w*h*4), out={w,h,data,blend:false};
 function px(x,y,c,a=255){x=Math.round(x);y=Math.round(y);if(x<0||x>=w||y<0||y>=h)return;let i=(x+y*w)*4,n=col(c);if(out.blend&&a<255&&data[i+3]){n=mix(data.readUIntBE(i,3),n,a/255);a=data[i+3]}data[i]=n>>16;data[i+1]=n>>8;data[i+2]=n;data[i+3]=a}
 function box(x,y,dx,dy,c,a=255){for(let j=0;j<dy;j++)for(let i=0;i<dx;i++)px(x+i,y+j,c,a)}
 function ln(x,y,X,Y,c,b=1,a=255){let n=Math.max(Math.abs(X-x),Math.abs(Y-y),1);for(let i=0;i<=n;i++)box(x+(X-x)*i/n-Math.floor((b-1)/2),y+(Y-y)*i/n-Math.floor((b-1)/2),b,b,c,a)}
 function oval(x,y,rx,ry,c,a=255){for(let j=-ry;j<=ry;j++){let v=Math.round(rx*Math.sqrt(1-(j/ry)**2));box(x-v,y+j,2*v+1,1,c,a)}}
 function ring(x,y,r,c,b=1,a=255){for(let n=0;n<r*8;n++){let t=n*Math.PI/(4*r);box(x+r*Math.cos(t),y+r*Math.sin(t),b,b,c,a)}}
 function poly(pts,c,a=255){
  let ys=pts.filter((_,i)=>i%2);
  for(let y=Math.min(...ys);y<=Math.max(...ys);y++){
   let hits=[];for(let i=0;i<pts.length;i+=2){let j=(i+2)%pts.length,v=pts[i+1],u=pts[j+1];if((y>=v&&y<u)||(y>=u&&y<v))hits.push(pts[i]+(y-v)*(pts[j]-pts[i])/(u-v))}
   hits.sort((a,b)=>a-b);for(let i=0;i<hits.length;i+=2)box(Math.round(hits[i]),y,Math.round(hits[i+1])-Math.round(hits[i])+1,1,c,a)
  }
 }
 function label(x,y,msg,c,s=1,sy=s,b=0,slant=0){for(let k=0;k<msg.length;k++){let g=glyphs[msg[k]];if(!g)continue;for(let j=0;j<7;j++)for(let i=0;i<5;i++)if(parseInt(g.slice(j*2,j*2+2),16)&(16>>i))for(let v=0;v<sy;v++)box(x+(6*k+i)*s+Math.round((7*sy-1-j*sy-v)*slant),y+j*sy+v,s+b,1,c)}}
 function grad(y,dy,c,d,steps=20){for(let i=0;i<dy;i++)box(0,y+i,w,1,mix(c,d,Math.floor(i/dy*steps)/steps))}
 function paste(src,x,y,mag=1,flip=false){for(let j=0;j<src.h;j++)for(let i=0;i<src.w;i++){let p=(j*src.w+i)*4;if(src.data[p+3])box(x+(flip?src.w-1-i:i)*mag,y+j*mag,mag,mag,src.data.readUIntBE(p,3),src.data[p+3])}}
 function png(path,mag=1){
  const chunk=(name,body)=>{let buf=Buffer.alloc(12+body.length);buf.writeUInt32BE(body.length);buf.write(name,4);body.copy(buf,8);buf.writeUInt32BE(z.crc32(buf.subarray(4,-4)),buf.length-4);return buf};
  let hdr=Buffer.alloc(13);hdr.writeUInt32BE(w*mag);hdr.writeUInt32BE(h*mag,4);hdr[8]=8;hdr[9]=6;
  let pixels=Buffer.alloc((w*mag*4+1)*h*mag);
  for(let y=0;y<h*mag;y++)for(let x=0;x<w*mag;x++)pixels.writeUInt32BE(data.readUInt32BE(4*(Math.floor(x/mag)+w*Math.floor(y/mag))),(w*mag*4+1)*y+x*4+1);
  fs.writeFileSync(path,Buffer.concat([Buffer.from('89504e470d0a1a0a','hex'),chunk('IHDR',hdr),chunk('IDAT',z.deflateSync(pixels)),chunk('IEND',Buffer.alloc(0))]))
 }
 // With "blend" on, see-through colors mix with what is there instead of replacing it.
 return Object.assign(out,{px,box,ln,oval,ring,poly,label,grad,paste,png})
}
const sprites={};
function sprite(id,title,frames,states={},use='ship',fps=6){
 const encode=f=>(use=='stage'?z.deflateSync(f.data):f.data).toString('base64');
 sprites[id]={format:'gamecrafters.sprite',format_version:3,type:'sprite',sprite_id:id,title,author:'GameCrafters',tags:['off-air',use],source:'pixelstudio',version:1,use,width:frames[0].w,height:frames[0].h,fps,palette:'',frames:frames.map(encode),states:Object.fromEntries(Object.entries(states).map(([k,v])=>[k,v.map(encode)]))}
}
module.exports={surface,sprite,sprites,ri,rand,srand,pick,mix};
