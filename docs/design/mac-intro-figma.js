// Figma Desktop development-plugin entry point. No network or existing-layer edits.
async function run(){
 const page=figma.currentPage, names=["Mac intro · 01 Ready","Mac intro · 02 Signal","Mac intro · 03 Home"];
 if(page.children.some(n=>names.includes(n.name))) throw Error("These frames already exist on this page. Run once on a new page.");
 const fonts=await figma.listAvailableFontsAsync();
 function pick(styles){for(const family of ["SF Pro Display","SF Pro","Inter"])for(const style of styles){const x=fonts.find(f=>f.fontName.family===family&&f.fontName.style===style);if(x)return x.fontName;}throw Error("No supported font available.");}
 const regular=pick(["Regular"]),bold=pick(["Bold","Semibold","Semi Bold"]);
 await Promise.all([figma.loadFontAsync(regular),figma.loadFontAsync(bold)]);
 const made=[];const rgb=hex=>{const h=parseInt(hex,16);return {r:(h>>16)/255,g:((h>>8)&255)/255,b:(h&255)/255}};
 const paint=hex=>[{type:"SOLID",color:rgb(hex)}];const place=(p,n,x,y)=>{p.appendChild(n);n.x=x;n.y=y;return n};
 function box(p,name,x,y,w,h,color,r){const n=figma.createRectangle();n.name=name;n.resize(w,h);n.cornerRadius=r;n.fills=paint(color);return place(p,n,x,y)}
 function text(p,name,value,x,y,w,size,color,heavy=false,align="LEFT"){const n=figma.createText();n.name=name;n.fontName=heavy?bold:regular;n.fontSize=size;n.characters=value;n.textAutoResize="HEIGHT";n.resize(w,n.height);n.textAlignHorizontal=align;n.fills=paint(color);return place(p,n,x,y)}
 function frame(name,i,fill){const n=figma.createFrame();n.name=name;n.resize(1040,650);n.fills=paint(fill);n.cornerRadius=15;n.clipsContent=true;place(page,n,figma.viewport.center.x-520+(i*1100),figma.viewport.center.y-325);made.push(n);return n}
 function button(p,label,x,y,w){const f=figma.createFrame();f.name=label;f.resize(w,44);f.cornerRadius=22;f.fills=paint("ddf1e8");place(p,f,x,y);text(f,label,label,0,11,w,15,"142522",true,"CENTER");return f}
 function launch(n,pulse){
  box(n,"Title bar",0,0,1040,42,"142725",0);
  ["f58783","f7c76b","76caa4"].forEach((x,i)=>box(n,"Window control "+i,18+i*19,15,11,11,x,6));
  text(n,"Window title","UtterDraft",370,11,300,14,"cbe0d9",true,"CENTER");
  box(n,"Waveform tile",443,172,154,110,"186357",28);
  const heights=pulse?[28,55,76,55,28]:[14,32,46,32,14];
  heights.forEach((h,i)=>box(n,"Waveform "+(i+1),479+(i*17),227-h/2,12,h,"d6fcb6",6));
  text(n,"UtterDraft wordmark","UtterDraft",270,309,500,60,"ffffff",true,"CENTER");
  text(n,"Subtitle","Your voice, ready to edit.",270,387,500,20,"b9d2ca",false,"CENTER");
  return button(n,"Skip intro",896,578,114);
 }
 try {
  const ready=frame(names[0],0,"0d1918"),signal=frame(names[1],1,"0d1918"),home=frame(names[2],2,"f4f3ed");
  const skipA=launch(ready,false),skipB=launch(signal,true);
  box(home,"Sidebar",0,0,224,650,"e4ece5",0);
  text(home,"Product","UtterDraft",30,42,166,22,"132a21",true);
  ["Home","Studio","History","Dictionary","Settings"].forEach((s,i)=>text(home,"Nav "+s,s,30,116+i*48,150,16,"1e473b",i===0));
  text(home,"Home heading","Talk it through.",268,99,620,48,"132a21",true);
  text(home,"Home subtitle","Record a thought, then turn it into an editable draft.",270,170,700,20,"426459");
  box(home,"Studio preview",270,230,696,200,"153d32",24);
  text(home,"Studio title","Dictation Studio",302,270,550,29,"ffffff",true);
  text(home,"Studio status","Local speech recognition",302,323,550,16,"cce8d6");
  const replay=button(home,"Replay intro",844,552,126);
  const wire=(source,trigger,target,transition)=>source.setReactionsAsync([{trigger,actions:[{type:"NODE",destinationId:target.id,navigation:"NAVIGATE",transition,preserveScrollPosition:false}]}]);
  const animate=(type,duration)=>({type,duration,easing:{type:"EASE_IN_AND_OUT"}});
  await wire(ready,{type:"AFTER_TIMEOUT",timeout:0.14},signal,animate("SMART_ANIMATE",0.32));
  await wire(signal,{type:"AFTER_TIMEOUT",timeout:0.38},home,animate("DISSOLVE",0.24));
  await wire(skipA,{type:"ON_CLICK"},home,null);await wire(skipB,{type:"ON_CLICK"},home,null);
  await wire(replay,{type:"ON_CLICK"},ready,null);
  page.selection=[ready];figma.viewport.scrollAndZoomIntoView([ready]);
  figma.closePlugin("Created three editable Mac intro frames. Present the Ready frame.");
 }catch(e){made.forEach(n=>n.remove());throw e;}
}
run().catch(e=>figma.closePlugin(String(e.message||e)));
