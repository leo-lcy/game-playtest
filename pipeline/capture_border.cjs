const {chromium} = require("playwright-core");
const fs = require("node:fs");
const [url, output, count, day] = process.argv.slice(2);
(async () => {
  const browser = await chromium.launch({...(process.env.CHROME_BIN ? {executablePath:process.env.CHROME_BIN} : {channel:"chrome"}),args:["--enable-unsafe-swiftshader"]});
  try {
    const page = await browser.newPage();
    await page.goto(url + "/game/index.html");
    await page.waitForFunction(() => typeof borderCommand === "function");
    const command = (...args) => page.evaluate(args => {
      borderCommand(...args); return JSON.parse(borderSnapshot);
    }, args);
    const canvas = page.locator("canvas");
    const shot = () => canvas.screenshot({type:"jpeg",quality:82});
    let before = await command("evaluate", Number(day));
    let frames = 0, recent = [];
    function save(buffer, repeats) {
      for(let j=0;j<repeats;j++) fs.writeFileSync(output+"/frames/"+String(++frames).padStart(6,"0")+".jpg",buffer);
    }
    for(let i=0;i<Number(count);i++){
      const input = {desk:before.desk,recent};
      const response = await fetch(url+"/api/decision",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify(input)});
      const decision = await response.json();
      if(!response.ok) throw Error(decision.error || "Invalid decision");
      const start = frames;
      save(await shot(),12);
      const after = await command("evaluate_stamp",before.revision,decision.choice);
      if(!after.feedback || after.revision!==before.revision) throw Error("Stamp was not applied");
      save(await shot(),18);
      const marker = {kind:after.feedback.includes("Correct!")?"reward":"citation",time_s:(start+12)/30,before:{},after:{feedback:after.feedback}};
      fs.appendFileSync(output+"/events.jsonl",JSON.stringify({start_s:start/30,end_s:frames/30,before,after,decision,markers:[marker]})+"\n");
      recent=[...recent,{desk:before.desk,choice:decision.choice,feedback:after.feedback}].slice(-4);
      if(i+1<Number(count)){
        await page.waitForFunction(revision=>{borderCommand("read");return JSON.parse(borderSnapshot).revision>revision},after.revision);
        before=await command("read");
      }
    }
    fs.writeFileSync(output+"/capture.json",JSON.stringify({frames,fps:30,phase:"sample_complete",completed:Number(count),adapter:"bordercheck",day:Number(day)}));
  }finally{await browser.close();}
})().catch(error=>{console.error(error);process.exitCode=1;});
