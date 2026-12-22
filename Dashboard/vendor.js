// Copies the browser builds the page loads from node_modules into ./vendor
const fs = require('fs'), path = require('path');
const files = {
  'lightweight-charts.js': 'lightweight-charts/dist/lightweight-charts.standalone.production.js',
  'echarts.js': 'echarts/dist/echarts.min.js',
  'd3.js': 'd3/dist/d3.min.js',
  'motion.js': 'motion/dist/motion.js',
  'three.module.js': 'three/build/three.module.js',
  'three.core.js': 'three/build/three.core.js',
};
fs.mkdirSync(path.join(__dirname, 'vendor'), { recursive: true });
for (const [to, from] of Object.entries(files))
  fs.copyFileSync(path.join(__dirname, 'node_modules', from), path.join(__dirname, 'vendor', to));
console.log('vendor/ ready:', Object.keys(files).join(', '));
