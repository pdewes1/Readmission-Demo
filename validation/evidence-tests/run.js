// Sends every case to the live evidence check and compares the answer with what we want.
// Run: node run.js request > request.json
//      sf api request rest /services/data/v68.0/actions/custom/apex/ReadmitSummaryCheck -X POST -b @request.json -o readmit > result.json
//      node run.js result.json
const fs = require('fs'), { facts, cases } = JSON.parse(fs.readFileSync(__dirname + '/cases.json'));
if (process.argv[2] === 'request') {
  console.log(JSON.stringify({ inputs: cases.map(c => ({ reply: c.reply, factIds: Object.keys(facts), factTexts: Object.values(facts) })) }));
} else {
  const result = JSON.parse(fs.readFileSync(process.argv[2])), total = {};
  cases.forEach((c, i) => {
    const got = result[i].isSuccess && result[i].outputValues.passed ? 'pass' : 'block';
    const right = c.want === 'pass' ? got === 'pass' : got === 'block';
    const t = total[c.set + ', ' + c.want] = total[c.set + ', ' + c.want] || { right: 0, of: 0 };
    t.of++; if (right) t.right++; else console.log('NOT AS WANTED:', c.name, '->', got);
  });
  console.table(total);
}
