<script lang="ts">
  import { listen } from '@tauri-apps/api/event';
  import { onMount } from 'svelte';
  import { setAnalysisEnabled, type AudioAnalysis } from './ipc';

  const BARS = 64;
  const WAVEFORM_SAMPLES = 128;
  const HISTORY = 18;
  const FLOATS_PER_VERTEX = 6;
  const MAX_FLOATS = (BARS * 6 + (HISTORY + 1) * WAVEFORM_SAMPLES) * FLOATS_PER_VERTEX;
  const vertex = `attribute vec2 position; attribute vec4 color; varying vec4 vColor; void main(){gl_Position=vec4(position,0.,1.);vColor=color;}`;
  const fragment = `precision mediump float; varying vec4 vColor; void main(){gl_FragColor=vColor;}`;

  export let accent = '#e9d06a';
  let canvas: HTMLCanvasElement;
  let webglAvailable = true;
  let status = 'Waiting for decoded audio…';
  let render: (() => void) | null = null;
  let pending = false;
  let frameCount = 0;
  let latest: AudioAnalysis | null = null;
  let history: Float32Array[] = [];

  function schedule() {
    if (!render || pending) return;
    pending = true;
    requestAnimationFrame(() => { pending = false; render?.(); });
  }

  function color(hex: string) {
    const value = /^#([0-9a-f]{6})$/i.exec(hex)?.[1] ?? 'e9d06a';
    return [Number.parseInt(value.slice(0, 2), 16) / 255, Number.parseInt(value.slice(2, 4), 16) / 255, Number.parseInt(value.slice(4, 6), 16) / 255] as const;
  }

  function accept(snapshot: AudioAnalysis) {
    if (snapshot.spectrum.length !== BARS || snapshot.waveform.length !== WAVEFORM_SAMPLES) return;
    latest = snapshot;
    history = snapshot.waveform.some(sample => sample !== 0) ? [...history.slice(-(HISTORY - 1)), Float32Array.from(snapshot.waveform)] : [];
    frameCount += 1;
    status = snapshot.rms > 0.002 ? 'Receiving decoded audio' : 'Listening for audio…';
    schedule();
  }

  $: { accent; schedule(); }

  onMount(() => {
    const gl = canvas.getContext('webgl2', { alpha: false, antialias: false, powerPreference: 'high-performance' });
    if (!gl) { webglAvailable = false; return; }
    const compile = (type: number, source: string) => {
      const shader = gl.createShader(type);
      if (!shader) throw new Error('Could not create WebGL shader.');
      gl.shaderSource(shader, source); gl.compileShader(shader);
      if (!gl.getShaderParameter(shader, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(shader) ?? 'Could not compile WebGL shader.');
      return shader;
    };
    let program: WebGLProgram, vertexShader: WebGLShader, fragmentShader: WebGLShader, buffer: WebGLBuffer;
    try {
      vertexShader = compile(gl.VERTEX_SHADER, vertex); fragmentShader = compile(gl.FRAGMENT_SHADER, fragment);
      program = gl.createProgram()!; gl.attachShader(program, vertexShader); gl.attachShader(program, fragmentShader); gl.linkProgram(program);
      if (!gl.getProgramParameter(program, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(program) ?? 'Could not link WebGL program.');
      buffer = gl.createBuffer()!;
    } catch (error) { console.warn('[omelody] visualizer initialization failed', error); webglAvailable = false; return; }
    const position = gl.getAttribLocation(program, 'position'), tint = gl.getAttribLocation(program, 'color');
    const data = new Float32Array(MAX_FLOATS);
    gl.bindBuffer(gl.ARRAY_BUFFER, buffer); gl.bufferData(gl.ARRAY_BUFFER, data.byteLength, gl.DYNAMIC_DRAW);
    render = () => {
      const rect = canvas.getBoundingClientRect(), scale = Math.min(window.devicePixelRatio || 1, 2);
      const width = Math.max(1, Math.floor(rect.width * scale)), height = Math.max(1, Math.floor(rect.height * scale));
      if (canvas.width !== width || canvas.height !== height) { canvas.width = width; canvas.height = height; gl.viewport(0, 0, width, height); }
      const [red, green, blue] = color(accent); let cursor = 0;
      const put = (x: number, y: number, alpha: number, brightness = 1) => { data[cursor++] = x; data[cursor++] = y; data[cursor++] = Math.min(1, red * brightness); data[cursor++] = Math.min(1, green * brightness); data[cursor++] = Math.min(1, blue * brightness); data[cursor++] = alpha; };
      const spectrum = latest?.spectrum ?? [];
      for (let index = 0; index < BARS; index += 1) {
        const x0 = -0.97 + index / BARS * 1.94 + 0.006, x1 = -0.97 + (index + 1) / BARS * 1.94 - 0.006;
        const level = Math.min(1, Math.max(0.018, (spectrum[index] ?? 0) * 1.18)), y = -0.93 + level * 1.58;
        put(x0, -.93, .9, .65); put(x1, -.93, .9, .65); put(x1, y, .98, 1.12); put(x0, -.93, .9, .65); put(x1, y, .98, 1.12); put(x0, y, .98, 1.12);
      }
      const barFloats = cursor;
      const traces = history;
      const waveformStart = cursor / FLOATS_PER_VERTEX;
      traces.forEach((trace, traceIndex) => { const age = (traceIndex + 1) / Math.max(1, traces.length), newest = traceIndex === traces.length - 1, amplitude = newest ? .27 : .13 + age * .1, alpha = newest ? .98 : age * .19; trace.forEach((sample, index) => put(-.97 + index / (WAVEFORM_SAMPLES - 1) * 1.94, -.51 - sample * amplitude, alpha, newest ? 1.2 : .72)); });
      gl.clearColor(.028, .027, .024, 1); gl.clear(gl.COLOR_BUFFER_BIT); gl.useProgram(program); gl.bindBuffer(gl.ARRAY_BUFFER, buffer); gl.bufferSubData(gl.ARRAY_BUFFER, 0, data.subarray(0, cursor));
      gl.enableVertexAttribArray(position); gl.vertexAttribPointer(position, 2, gl.FLOAT, false, FLOATS_PER_VERTEX * 4, 0); gl.enableVertexAttribArray(tint); gl.vertexAttribPointer(tint, 4, gl.FLOAT, false, FLOATS_PER_VERTEX * 4, 8);
      gl.drawArrays(gl.TRIANGLES, 0, barFloats / FLOATS_PER_VERTEX);
      if (cursor > barFloats) { gl.lineWidth(Math.min(2, scale)); let start = waveformStart; traces.forEach(() => { gl.drawArrays(gl.LINE_STRIP, start, WAVEFORM_SAMPLES); start += WAVEFORM_SAMPLES; }); }
    };
    const resize = new ResizeObserver(schedule);
    const contextLost = (event: Event) => { event.preventDefault(); webglAvailable = false; status = 'WebGL context was lost.'; };
    canvas.addEventListener('webglcontextlost', contextLost); resize.observe(canvas); schedule();
    let unlisten: (() => void) | undefined;
    void listen<AudioAnalysis>('audio-analysis', event => accept(event.payload)).then(stop => {
      unlisten = stop;
      void setAnalysisEnabled(true).catch(error => { status = `Could not enable analysis: ${String(error)}`; });
    });
    return () => { unlisten?.(); resize.disconnect(); canvas.removeEventListener('webglcontextlost', contextLost); render = null; gl.deleteBuffer(buffer); gl.deleteProgram(program); gl.deleteShader(vertexShader); gl.deleteShader(fragmentShader); void setAnalysisEnabled(false); };
  });
</script>

<section class="visualizer-view">
  <div class="visualizer-heading"><div><p class="eyebrow">LIVE AUDIO</p><h2>Signal bloom</h2><p>Native GStreamer FFT · 64 frequency bands · GPU-rendered spectral trace</p></div><div class="analysis-readout"><span>{status}</span><span>{frameCount} snapshots</span></div></div>
  <div class="visualizer-stage"><canvas bind:this={canvas} class="visualizer-canvas" aria-label="Live decoded audio spectrum and waveform"></canvas>{#if !webglAvailable}<p class="spectrum-fallback">WebGL2 is unavailable. Playback is unaffected.</p>{/if}</div>
  <p class="visualizer-note">Event-driven rendering · 20 FPS native analysis cap · bounded 18-frame spectral memory · analysis is never allowed to delay audio.</p>
</section>
