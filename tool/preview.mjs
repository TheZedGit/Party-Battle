// Serve only the generated Flutter web bundle on loopback.
import { createServer } from 'node:http';
import { readFile, realpath } from 'node:fs/promises';
import { extname, resolve, sep } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = await realpath(fileURLToPath(new URL('../build/web/', import.meta.url)));
const types = {'.js':'text/javascript', '.mjs':'text/javascript', '.html':'text/html', '.css':'text/css', '.json':'application/json', '.wasm':'application/wasm', '.png':'image/png', '.otf':'font/otf', '.ttf':'font/ttf'};
createServer(async (req,res)=>{
  try {
    const path = decodeURIComponent(new URL(req.url,'http://127.0.0.1').pathname);
    const file = resolve(root, path==='/'?'index.html':path.slice(1));
    if (!file.startsWith(root+sep) || !(await realpath(file)).startsWith(root+sep)) throw Error();
    const data = await readFile(file);
    res.writeHead(200, {'Content-Type':types[extname(file)]??'application/octet-stream','Cache-Control':'no-store'});
    res.end(data);
  } catch {
    res.writeHead(404).end();
  }
}).listen(7357,'127.0.0.1',()=>console.log('Party Battle http://127.0.0.1:7357'));
