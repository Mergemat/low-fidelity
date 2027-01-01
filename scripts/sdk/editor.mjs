// MUD 0.0.1 still ships the native Canvas host, but only emits a default
// HTML editor. Compile our scenes and factory banks with the 0.6 view
// compiler. Only its UI and metadata enter the product.
import { execFileSync } from 'node:child_process'
import { copyFileSync, mkdirSync, readFileSync, readdirSync, rmSync, writeFileSync } from 'node:fs'
import { taps } from './taps.mjs'
import { join } from 'node:path'

const [plugin, build, viewCompiler] = process.argv.slice(2)
const dir = join(build, 'scene', plugin)
const read = path => readFileSync(path, 'utf8')
rmSync(dir, { recursive: true, force: true })
mkdirSync(dir, { recursive: true })
for (const file of readdirSync(plugin)) {
    if (/\.(mudx|toml|wgsl|json)$/.test(file)) copyFileSync(join(plugin, file), join(dir, file))
}
const src = read(join(plugin, 'Sound.mud'))
const code = src.match(/code: "(\w+)"/)[1]
const params = src.match(/params \{\n([\s\S]+?)\n\}/)[1].split('\n').flatMap(line => {
    if (!line.trim() || line.trim().startsWith('//')) return []
    const [, id, value] = line.trim().match(/^(\w+) = (.+)$/)
    const label = value.match(/label: ("[^"]+")/)?.[1]
    const meta = label ? ' ' + label : ''
    const domain = value.split(/ \{ (?:smooth|label):/)[0]
    if (!domain.includes(' in ')) return ['param ' + id + meta + ': Choice = ' + domain.replaceAll(': ', '=') + ';']
    const unit = domain.match(/(ms|dB|Hz) in /)?.[1] || 'Float'
    const smooth = value.match(/smooth: (\d+ms)/)?.[1] || '10ms'
    return ['param ' + id + meta + ': ' + unit + ' = ' + domain + ' smooth ' + smooth + ';']
})
const meters = taps.map((n,i) => n+'=value(meter'+i+');').join('\n')
const binding = taps.map((_,i) => 'observe meter'+i+' = 0;').join('\n')
const io = 'input*midiVelocity(0)'
const stub = ['plugin '+plugin+' "'+code+'" {', 'view "View.mudx";', ...params,
    'tail '+src.match(/tail: (\w+)/)[1]+';', 'process {', binding, 'output = '+io+';', '}',
    'analysis {', meters, '}', '}'].join('\n')
writeFileSync(join(dir, 'Sound.mud'), stub)
execFileSync(viewCompiler, ['portable', join(dir, 'Sound.mud'), '--out', join(dir, 'export')], {stdio:'inherit'})
