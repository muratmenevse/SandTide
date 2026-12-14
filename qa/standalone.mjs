import {readFileSync,writeFileSync} from 'node:fs'
const html=readFileSync('dist/index.html','utf8')
const script=html.match(/<script [^>]*src="\/([^"]+)"><\/script>/)
const js=readFileSync('dist/'+script[1],'utf8')
writeFileSync('Sand Tide.html',html.replace(script[0],()=>'<script type="module">'+js+'</script>'))
