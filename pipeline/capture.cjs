const {eventKinds} = require("./event_adapters.cjs");
const {chromium} = require("playwright-core");
const fs = require("node:fs");
const [url, output, count, adapter] = process.argv.slice(2);
(async () => {
  const browser = await chromium.launch({...(process.env.CHROME_BIN ? {executablePath:process.env.CHROME_BIN} : {channel:"chrome"}),args:["--enable-unsafe-swiftshader"]});
  try {
    const page = await browser.newPage();
    await page.goto(url + "/game/index.html");
    const dig = adapter === "dig";
    const hook = dig ? "submissionCommand" : "digCommand";
    const snapshot = dig ? "submissionSnapshot" : "digSnapshot";
    await page.waitForFunction(name => typeof window[name] === "function",hook);
    const command = (...args) => page.evaluate(({hook,snapshot,args}) => {
      window[hook](...args); return JSON.parse(window[snapshot]);
    }, {hook,snapshot,args});
    const screenshot = async () => dig ? page.evaluate(() => {
      const c = document.createElement("canvas"); c.width=640; c.height=360;
      c.getContext("2d").drawImage(document.querySelector("canvas"),0,0,640,360);
      return c.toDataURL("image/jpeg",0.85).split(",")[1];
    }) : (await page.locator("canvas").screenshot({type:"jpeg",quality:82})).toString("base64");
    const draw = () => page.evaluate(() => new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve))));
    const inputs = {wait:"",left:"move_left",right:"move_right",fire:"fire",left_fire:"move_left,fire",right_fire:"move_right,fire"};
    await draw();
    fs.writeFileSync(output+"/intro.jpg", await screenshot(), "base64");
    await command("start");
    await draw();
    let recent = [], frames = 0, phase = "descent", completed = 0;
    function save(frame, repeats = 1) {
      for(let j=0;j<repeats;j++) fs.writeFileSync(output+"/frames/"+String(++frames).padStart(6,"0")+".jpg",frame,"base64");
    }
    for(let i=0;i<Number(count);i++){
      const before = await command("read");
      phase = dig ? before.phase : before.view.phase;
      if(phase !== (dig ? "descent":"battle")) break;
      const frame = await screenshot();
      const input = dig ? {frame,recent} : {view:before.view,actions:before.actions,recent};
      const response = await fetch(url+"/api/decision",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify(input)});
      const decision = await response.json();
      if(!response.ok) throw Error(decision.error || "Invalid decision");
      const start = frames;
      let after;
      let previous = dig ? before : before.view;
      const markers = [];
      function mark(next) {
        for (const kind of eventKinds(adapter, previous, next)) {
          markers.push({kind, time_s:(frames-1)/30, before:previous, after:next});
        }
        previous = next;
      }
      if(dig) {
        if(!Object.hasOwn(inputs,decision.choice)) throw Error("Invalid decision");
        await command("act",inputs[decision.choice]);
        for(let j=0;j<6;j++){
          await command("advance");
          await page.waitForFunction(() => {submissionCommand("read");return JSON.parse(submissionSnapshot).paused;});
          await draw();
          after = await command("read");
          save(await screenshot());
          mark(after);
          if(after.phase!=="descent") break;
        }
      } else {
        save(frame, 12);
        after = await command("act",before.revision,decision.choice);
        if(after.revision !== before.revision+1) throw Error("Game rejected action");
        let samples=0;
        do {
          await page.waitForTimeout(100);
          save(await screenshot(),3);
          after=await command("read");
          mark(after.view);
        } while(after.view.phase==="waiting" && ++samples<120);
        if(after.view.phase==="waiting") throw Error("Opponent turn did not finish");
      }
      const event = {markers,start_s:start/30,end_s:frames/30,before:dig?before:before.view,after:dig?after:after.view,decision};
      fs.appendFileSync(output+"/events.jsonl",JSON.stringify(event)+"\n");
      recent=[...recent,dig?decision.choice:{action:decision.labels[decision.choice],turn:after.view.turn,status:after.view.status}].slice(-5);
      phase=dig?after.phase:after.view.phase;
      completed++;
    }
    if(!frames) throw Error("No gameplay frames recorded");
    fs.writeFileSync(output+"/capture.json", JSON.stringify({frames,phase,fps:30,completed,adapter}));
  } finally {await browser.close();}
})().catch(error=>{console.error(error);process.exitCode=1;});
