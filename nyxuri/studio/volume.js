// The offline bundle carries the Shell's actual GridMesh shaders under the
// script CSP hash. Only the dialect and Qt's binding qualifiers differ here.
function createSpatialVolume() {
  const sources=/* SPATIAL_SHADERS */null;
  const uniforms=new Float32Array(48);
  let surface,gl,program,block,vertices,triangles,count;
  let stopped=false;

  function attach(stage,source) {
    const shader=gl.createShader(stage);
    gl.shaderSource(shader,source
      .replace("#version 440","#version 300 es\nprecision highp float;")
      .replace("layout(std140, binding = 0)","layout(std140)")
      .replace(/layout\(location = \d+\) (?=(in|out) \w+ (normal|grain);)/g,""));
    gl.compileShader(shader);
    gl.attachShader(program,shader);
    gl.deleteShader(shader);
  }

  function setup() {
    surface=document.createElement("canvas");
    gl=surface.getContext("webgl2",{
      alpha:true,antialias:true,depth:true,failIfMajorPerformanceCaveat:true
    });
    if (!gl) return false;
    program=gl.createProgram();
    attach(gl.VERTEX_SHADER,sources[0]);
    attach(gl.FRAGMENT_SHADER,sources[1]);
    gl.linkProgram(program);
    if (!gl.getProgramParameter(program,gl.LINK_STATUS)) return false;
    gl.useProgram(program);
    gl.enable(gl.DEPTH_TEST);

    // Attribute 0 (qt_Vertex) only supplies the default w=1. Upload the
    // closed UV grid and its index buffer once for every pose and shape.
    const cols=144, rows=32, stride=rows+1;
    const uv=new Float32Array((cols+1)*stride*2);
    const indices=new Uint16Array(cols*rows*6);
    count=0;
    for (let i=0;i<=cols;i++) for (let j=0;j<=rows;j++) {
      const a=i*stride+j, b=a+stride;
      uv[2*a]=i/cols;
      uv[2*a+1]=j/rows;
      if (i<cols && j<rows) {
        indices.set([a,b,a+1,a+1,b,b+1],count);
        count+=6;
      }
    }
    vertices=gl.createBuffer();
    gl.bindBuffer(gl.ARRAY_BUFFER,vertices);
    gl.bufferData(gl.ARRAY_BUFFER,uv,gl.STATIC_DRAW);
    gl.vertexAttribPointer(1,2,gl.FLOAT,false,0,0);
    gl.enableVertexAttribArray(1);
    triangles=gl.createBuffer();
    gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER,triangles);
    gl.bufferData(gl.ELEMENT_ARRAY_BUFFER,indices,gl.STATIC_DRAW);
    block=gl.createBuffer();
    gl.bindBufferBase(gl.UNIFORM_BUFFER,0,block);
    gl.bufferData(gl.UNIFORM_BUFFER,uniforms.byteLength,gl.DYNAMIC_DRAW);
    return gl.getError()===gl.NO_ERROR;
  }

  function dispose() {
    stopped=true;
    if (gl && !gl.isContextLost()) {
      for (const buffer of [block,triangles,vertices]) if (buffer) gl.deleteBuffer(buffer);
      if (program) gl.deleteProgram(program);
      gl.getExtension("WEBGL_lose_context")?.loseContext();
    }
    gl=surface=program=block=triangles=vertices=null;
    return false;
  }

  function draw(ctx,plan) {
    if (stopped || !sources) return false;
    try {
      if ((!gl && !setup()) || gl.isContextLost()) return dispose();
      const {w,h,camera,mark,colors,options}=plan;
      // A radius of four model units encloses every swept section. Project
      // that sphere at its near edge, including the off-axis displacement.
      // This keeps the MSAA depth buffer small on wide desks and PNGs.
      const sx=ctx.canvas.width/w,sy=ctx.canvas.height/h;
      const [x,y,z]=mark.screen,r=4*mark.size;
      const skew=camera.lens*Math.max(Math.abs(x-camera.cx),Math.abs(y-camera.cy));
      const radius=r*(camera.scale+skew)/(1-(z+r)*camera.lens);
      const tile=128*Math.ceil((2*radius*Math.max(sx,sy)+4)/128);
      const width=Math.min(tile,ctx.canvas.width),height=Math.min(tile,ctx.canvas.height);
      const left=Math.max(0,Math.min(ctx.canvas.width-width,Math.round(x*sx-width/2)))/sx;
      const top=Math.max(0,Math.min(ctx.canvas.height-height,Math.round(y*sy-height/2)))/sy;
      if (surface.width!==width) surface.width=width;
      if (surface.height!==height) surface.height=height;
      gl.viewport(0,0,width,height);
      // std140 buf in spatial_sweep: two scalars and two padding floats
      // follow the matrix. The shared painter applies opacity and coverage.
      uniforms.set([2*sx/width,0,0,0, 0,-2*sy/height,0,0, 0,0,1,0, -1,1,0,1, 1,options.kind]);
      uniforms.set([camera.cx-left,camera.cy-top,camera.scale,camera.lens],20);
      uniforms.set([...mark.center,mark.size],24);
      uniforms.set([mark.yaw,mark.pitch,mark.roll,camera.projection],28);
      let offset=32;
      for (const rgb of [colors.primary,colors.cool,colors.warm,colors.deep]) {
        uniforms.set([rgb[0]/255,rgb[1]/255,rgb[2]/255,1],offset);
        offset+=4;
      }
      gl.bufferSubData(gl.UNIFORM_BUFFER,0,uniforms);
      gl.clear(gl.COLOR_BUFFER_BIT|gl.DEPTH_BUFFER_BIT);
      gl.drawElements(gl.TRIANGLES,count,gl.UNSIGNED_SHORT,0);
      if (gl.isContextLost()) return dispose();
      ctx.drawImage(surface,left,top,width/sx,height/sy);
      return true;
    } catch {
      // Return control to the CPU painter in the very same frame. Retry
      // only on the next visit to avoid thrashing software-only drivers.
      return dispose();
    }
  }
  return {draw,dispose};
}
