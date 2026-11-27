// Dependency-free preview server, works with Node 18+ on Windows/macOS/Linux.
const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');
const root = path.resolve(__dirname, '..');
const mime = { '.html': 'text/html; charset=utf-8', '.css': 'text/css; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.svg': 'image/svg+xml', '.json': 'application/json; charset=utf-8', '.png': 'image/png' };
const port = Number(process.env.PORT || 5173);
http.createServer((req, res) => {
    const pathname = decodeURIComponent(new URL(req.url || '/', 'http://127.0.0.1').pathname);
    const filename = path.resolve(root, '.' + pathname.replace(/\/$/, '/index.html'));
    if (!(filename === root || filename.startsWith(root + path.sep))) {
        res.writeHead(403).end('Forbidden');
        return;
    }
    const actual = fs.existsSync(filename) && fs.statSync(filename).isFile() ? filename : path.join(root, 'index.html');
    fs.readFile(actual, (err, data) => {
        if (err) {
            res.writeHead(404).end('Not found');
            return;
        }
        res.setHeader('Content-Type', mime[path.extname(actual)] || 'application/octet-stream');
        res.setHeader('Cache-Control', 'no-store');
        if (path.extname(actual) === '.html' && process.env.RTG_DISABLE_DEV_FIXTURES !== '1') {
            const html = data.toString('utf8').replace('<!--RTG_DEV_FLAG-->', '<script>window.__RTG_DEV_MODE__ = true;</script>');
            res.writeHead(200).end(html);
        }
        else
            res.writeHead(200).end(data);
    });
}).listen(port, '127.0.0.1', () => console.log(`Ready to Go Admin preview: http://localhost:${port}`));
