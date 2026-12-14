import {createServer} from 'node:http'
import {readFileSync} from 'node:fs'
import {networkInterfaces} from 'node:os'
const ip=Object.values(networkInterfaces()).flat().find(a=>a.family==='IPv4'&&/^(10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.)/.test(a.address))?.address
if(!ip) throw Error('Connect to Wi-Fi first')
const html=readFileSync(new URL('../Sand Tide.html',import.meta.url))
const server=createServer((req,res)=>{
 if(req.url!=='/'||!['GET','HEAD'].includes(req.method)){res.writeHead(404);res.end();return}
 res.writeHead(200,{'Content-Type':'text/html; charset=utf-8','Cache-Control':'no-store'})
 res.end(html)
})
server.listen(4173,ip,async()=>{
 const url='http://'+ip+':4173/'
 const response=await fetch(url)
 console.log(url,response.status,(await response.text())===html.toString())
})
