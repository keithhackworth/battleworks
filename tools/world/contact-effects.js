'use strict';

const values={
 damage:['None','Fixed','Impact','Continuous','Destroy'],
 unit:['Points','Percent'],frequency:['Contact','Periodic'],force:['None','Normal','Amplified'],
 scoreFrequency:['Contact','Attempt','Deployment','Cooldown'],visual:['None','Flash'],
};
const ranges={amount:[0,100000],interval:[.05,3600],impactSpeed:[0,1000],knockback:[0,100],scoreCooldown:[.05,3600],points:[0,10000]};
const id=value=>typeof value==='string'&&value.length<=40&&/^[A-Za-z][A-Za-z0-9_-]*$/.test(value);
function validate(config) {
 if (!config||typeof config!=='object'||Array.isArray(config)) throw new Error('Invalid Contact Effects');
 for (const [key,value] of Object.entries(config)) {
  if (Object.hasOwn(values,key)) { if(!values[key].includes(value)) throw new Error(`Invalid contact ${key}`); }
  else if (Object.hasOwn(ranges,key)) {
   const [min,max]=ranges[key];
   if(!Number.isFinite(value)||value<min||value>max) throw new Error(`Invalid contact ${key}`);
  } else if(key==='checkpointReset') {
   if(typeof value!=='boolean') throw new Error('Invalid checkpoint reset setting');
  } else if(key==='teams') {
   if(!Array.isArray(value)||value.length>12||!value.every(id)||new Set(value).size!==value.length) throw new Error('Invalid contact teams');
  } else if(key==='scoreTeam') {
   if(!id(value)) throw new Error('Invalid score team');
  } else if(key==='sound') {
   if(typeof value!=='string'||value.length>160||(value!==''&&!/^[A-Za-z0-9][A-Za-z0-9_-]*$/.test(value))) throw new Error('Invalid contact sound catalog key');
  } else throw new Error(`Unknown Contact Effects field: ${key}`);
 }
 if(config.unit==='Percent'&&(config.amount??10)>100) throw new Error('Contact percentage must be 0–100');
 if(config.points!==undefined&&(!Number.isInteger(config.points)||(config.points>0&&!id(config.scoreTeam)))) throw new Error('Select a valid score team and whole points');
}
module.exports={validate};
