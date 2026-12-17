(function(){
var t=document.querySelector("time[data-ts]");
if(t){var d=new Date(+t.getAttribute("data-ts")*1000),h=d.getHours(),m=d.getMinutes(),p=function(n){return(n<10?"0":"")+n};
t.textContent=p(d.getMonth()+1)+"/"+p(d.getDate())+"/"+d.getFullYear()+" at "+((h+11)%12+1)+":"+p(m)+" "+(h<12?"AM":"PM");}
var svg=document.querySelector(".ichart[data-pts]");if(!svg)return;
var pts;try{pts=JSON.parse(svg.getAttribute("data-pts"))}catch(e){return}if(!pts||!pts.length)return;
var tip=svg.parentNode.querySelector(".itip"),hl=svg.querySelector(".hl"),hd=svg.querySelector(".hd");
function coins(x){return x.replace(/(\d)([gsc])\b/g,'$1<i class="cn $2">$2</i>')}
function show(ev){var r=svg.getBoundingClientRect();if(!r.width)return;var x=(ev.clientX-r.left)/r.width*600,b=pts[0];
pts.forEach(function(q){if(Math.abs(q[0]-x)<Math.abs(b[0]-x))b=q});
hl.setAttribute("x1",b[0]);hl.setAttribute("x2",b[0]);hl.setAttribute("visibility","visible");
hd.setAttribute("cx",b[0]);hd.setAttribute("cy",b[1]);hd.setAttribute("visibility","visible");
tip.innerHTML="<b>"+b[2]+"</b>"+coins(b[3])+(b[4]!=null?" \u00b7 "+b[4].toLocaleString("en-US")+" listed":"");
var px=b[0]/600*r.width;tip.style.left=Math.max(70,Math.min(r.width-70,px))+"px";tip.hidden=false}
function hide(){tip.hidden=true;hl.setAttribute("visibility","hidden");hd.setAttribute("visibility","hidden")}
svg.addEventListener("pointermove",show);svg.addEventListener("pointerdown",show);
svg.addEventListener("pointerleave",function(e){if(e.pointerType==="mouse")hide()});
document.addEventListener("pointerdown",function(e){if(!svg.contains(e.target))hide()});
})();