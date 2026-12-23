import os, re, sys, math, numpy as np, moderngl
from PIL import Image
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "shaders")
IRIS = """#define MC_VERSION 12111
#define IRIS_VERSION 10800
#define MC_RENDER_STAGE_NONE 0
#define MC_RENDER_STAGE_SUN 4
#define MC_RENDER_STAGE_MOON 5
"""
def resolve(path):
    out=[]
    for line in open(path):
        m=re.match(r'\s*#include\s+"([^"]+)"',line)
        if m: out.append(resolve(os.path.join(ROOT,m.group(1).lstrip("/"))))
        else: out.append(line)
    return "".join(out)
REPL=[("gl_NormalMatrix","h_NM"),("gl_Vertex","h_Vertex"),("gl_Normal","h_Normal"),("gl_Color","h_Color"),("gl_MultiTexCoord0","h_UV0"),
      ("gl_MultiTexCoord1","h_UV1"),("gl_ModelViewMatrix","h_MV"),("gl_ProjectionMatrix","h_P"),("gl_NormalMatrix","h_NM"),
      ("gl_TextureMatrix[0]","mat4(1.0)"),("gl_TextureMatrix[1]","mat4(1.0)"),("ftransform()","(h_P*h_MV*h_Vertex)")]
def load(name, folder=""):
    srcs={}
    for st in ("vsh","fsh"):
        p=os.path.join(ROOT,folder,f"{name}.{st}")
        s=resolve(p)
        lines=s.split("\n")
        body="\n".join(lines[1:])
        for a,b in REPL: body=body.replace(a,b)
        hdr="#version 330 core\n"+IRIS
        if st=="vsh":
            hdr+="in vec4 h_Vertex; in vec3 h_Normal; in vec4 h_Color; in vec4 h_UV0; in vec4 h_UV1;\nuniform mat4 h_MV; uniform mat4 h_P; uniform mat3 h_NM;\n"
        srcs[st]=hdr+body
    return srcs
def tgt(fsh):
    m=re.search(r'/\*\s*RENDERTARGETS:\s*([\d,\s]+)\*/',fsh)
    return [int(x) for x in m.group(1).split(",")] if m else [0]

def perspective(fov,aspect,n,f):
    t=1/math.tan(math.radians(fov)/2)
    return np.array([[t/aspect,0,0,0],[0,t,0,0],[0,0,(f+n)/(n-f),2*f*n/(n-f)],[0,0,-1,0]],dtype='f4')
def ortho(l,r,b,t,n,f):
    return np.array([[2/(r-l),0,0,-(r+l)/(r-l)],[0,2/(t-b),0,-(t+b)/(t-b)],[0,0,-2/(f-n),-(f+n)/(f-n)],[0,0,0,1]],dtype='f4')
def lookdir(fwd,up=(0,1,0)):
    f=np.array(fwd,float); f/=np.linalg.norm(f); u=np.array(up,float)
    s=np.cross(f,u); s/=np.linalg.norm(s); u=np.cross(s,f)
    M=np.eye(4); M[0,:3]=s; M[1,:3]=u; M[2,:3]=-f; return M.astype('f4')
def trans(x,y,z): M=np.eye(4,dtype='f4'); M[:3,3]=[x,y,z]; return M
def gl(m): return tuple(np.asarray(m,dtype='f4').T.flatten())  # column-major

PROPS=os.path.join(ROOT,"shaders.properties")
def read_scales():
    sc={}
    for line in open(PROPS):
        m=re.match(r'\s*size\.buffer\.colortex(\d+)\s*=\s*([\d.]+)\s+([\d.]+)',line)
        if m: sc[int(m.group(1))]=(float(m.group(2)),float(m.group(3)))
    return sc
def pass_scale(name):
    for line in open(PROPS):
        m=re.match(r'\s*scale\.'+name+r'\s*=\s*([\d.]+)\s*$',line)
        if m: return float(m.group(1))
    return 1.0
def load_custom(ctx):
    tex={}
    for line in open(PROPS):
        m=re.match(r'\s*customTexture\.(\w+)\s*=\s*(.+)',line)
        if not m: continue
        name,parts=m.group(1),m.group(2).split()
        path=os.path.join(ROOT,parts[0])
        if len(parts)>1 and parts[1]=="TEXTURE_3D":
            w,h,d=int(parts[3]),int(parts[4]),int(parts[5])
            t=ctx.texture3d((w,h,d),1 if parts[2]=="R8" else 4,open(path,'rb').read())
        elif len(parts)>1 and parts[1]=="TEXTURE_2D":
            t=ctx.texture((int(parts[3]),int(parts[4])),1,open(path,'rb').read(),dtype='nu2')
        else:
            img=Image.open(path).convert("RGBA")
            t=ctx.texture(img.size,4,img.tobytes())
        t.filter=(moderngl.LINEAR,moderngl.LINEAR); t.repeat_x=t.repeat_y=True
        if hasattr(t,'repeat_z'): t.repeat_z=True
        tex[name]=t
    return tex

class Sim:
    def bufsize(s,i):
        sx,sy=s.scale.get(i,(1.0,1.0))
        if sx>4: return (int(sx),int(sy))  # taille absolue (ex. 512 512)
        return (max(1,int(s.W*sx)),max(1,int(s.H*sy)))
    def __init__(s, W=640, H=360, folder="", shadowRes=1024):
        s.W,s.H=W,H; s.folder=folder
        s.ctx=moderngl.create_standalone_context(backend='egl')
        s.ctx.enable(moderngl.DEPTH_TEST)
        s.scale=read_scales()
        s.ct=[s.ctx.texture(s.bufsize(i),4,dtype='f4') for i in range(16)]
        for t in s.ct: t.filter=(moderngl.LINEAR,moderngl.LINEAR); t.repeat_x=t.repeat_y=False
        s.depth=s.ctx.depth_texture((W,H)); s.depth1=s.ctx.depth_texture((W,H))
        for d in (s.depth,s.depth1): d.compare_func=''; d.filter=(moderngl.NEAREST,moderngl.NEAREST)
        s.SR=shadowRes
        s.sdepth=s.ctx.depth_texture((shadowRes,shadowRes)); s.sdepth1=s.ctx.depth_texture((shadowRes,shadowRes))
        for d in (s.sdepth,s.sdepth1): d.compare_func=''; d.filter=(moderngl.LINEAR,moderngl.LINEAR); d.repeat_x=d.repeat_y=False
        s.scol=s.ctx.texture((shadowRes,shadowRes),4,dtype='f2')
        s.white=s.ctx.texture((1,1),4,data=bytes([255,255,255,255]))
        s.flatn=s.ctx.texture((1,1),4,data=bytes([128,128,255,255]))
        s.black=s.ctx.texture((1,1),4,data=bytes([0,0,0,0]))
        s.custom=load_custom(s.ctx)
        s.progs={}
        quad=np.array([-1,-1,0,0, 1,-1,1,0, -1,1,0,1, 1,1,1,1],dtype='f4')
        s.quadbuf=s.ctx.buffer(quad)
        s.frame=0; s.time=100.0
    def prog(s,name):
        if name not in s.progs:
            src=load(name,s.folder)
            try: p=s.ctx.program(vertex_shader=src["vsh"],fragment_shader=src["fsh"])
            except Exception as e:
                print("COMPILE FAIL",name,str(e)[:2000]); raise
            s.progs[name]=(p,tgt(src["fsh"]))
        return s.progs[name]
    def setu(s,p,extra):
        U=dict(s.U); U.update(extra)
        for k,v in U.items():
            if k in p:
                try: p[k].value=v
                except Exception as e: print("uniform",k,e)
    def bindsamplers(s,p,shadow=False):
        names={f"colortex{i}":s.ct[i] for i in range(16)}
        names.update(s.custom)
        names.update(depthtex0=s.depth,depthtex1=s.depth1,shadowtex0=s.sdepth,shadowtex1=s.sdepth1,shadowcolor0=s.scol,
                     gtexture=s.white,normals=s.flatn,specular=s.black)
        unit=0
        for n,t in names.items():
            if n in p:
                t.use(unit); p[n].value=unit; unit+=1
    def geometry(s, quads):
        # quad: (4 positions, normal, color rgba, lightmap(lx,ly), entityId)
        data=[]
        for q in quads:
            P,N,C,LM,ID=q
            for i in (0,1,2,0,2,3):
                data+= list(P[i])+[1.0]+list(N)+list(C)+[0.5,0.5,0,1]+[LM[0],LM[1],0,1]+[ID,0,0,0]
        return s.ctx.buffer(np.array(data,dtype='f4'))
    def draw(s,name,buf,fbo_targets,extraU,blend=False,shadow=False,depthfbo=None):
        p,_=s.prog(name)
        s.setu(p,extraU); s.bindsamplers(p)
        fmt=[]; attrs=[]
        for a,n in (("h_Vertex",4),("h_Normal",3),("h_Color",4),("h_UV0",4),("h_UV1",4),("mc_Entity",4)):
            if a in p: fmt.append(f"{n}f"); attrs.append(a)
            else: fmt.append(f"{n}x4")
        if not attrs: return
        vao=s.ctx.vertex_array(p,[(buf," ".join(fmt),*attrs)])
        if blend: s.ctx.enable(moderngl.BLEND); s.ctx.blend_func=(moderngl.SRC_ALPHA,moderngl.ONE_MINUS_SRC_ALPHA)
        else: s.ctx.disable(moderngl.BLEND)
        vao.render(moderngl.TRIANGLES)
        s.ctx.disable(moderngl.BLEND)
    def fullscreen(s,name,extraU=None):
        p,targets=s.prog(name)
        s.setu(p,extraU or {}); s.bindsamplers(p)
        size=s.bufsize(targets[0])
        outs=[s.ctx.texture(size,4,dtype='f4') for _ in targets]
        fbo=s.ctx.framebuffer(color_attachments=outs)
        k=pass_scale(name); fbo.use()
        if k<1: fbo.clear(1e3,1e3,1e3,1e3)  # zone non dessinée : valeurs absurdes, une lecture au mauvais endroit se voit
        s.ctx.viewport=(0,0,int(size[0]*k),int(size[1]*k)); s.ctx.disable(moderngl.DEPTH_TEST)
        fmt="2f 2f"
        attrs=[a for a in ("h_Vertex","h_UV0") if a in p]
        if "h_Vertex" in p and "h_UV0" in p: vao=s.ctx.vertex_array(p,[(s.quadbuf,"2f 2f","h_Vertex","h_UV0")])
        elif "h_Vertex" in p: vao=s.ctx.vertex_array(p,[(s.quadbuf,"2f 8x","h_Vertex")])
        else: vao=s.ctx.vertex_array(p,[(s.quadbuf,"8x 2f","h_UV0")])
        # h_Vertex is vec4 attr; 2f fills xy, z=0 w=1 default
        s.setu(p,{"h_MV":gl(np.eye(4)),"h_P":gl(np.eye(4))})
        vao.render(moderngl.TRIANGLE_STRIP)
        s.ctx.viewport=(0,0,s.W,s.H)
        s.ctx.enable(moderngl.DEPTH_TEST)
        for t,i in zip(outs,targets):
            s.ct[i].release(); s.ct[i]=outs[outs.index(t)]
            s.ct[i].filter=(moderngl.LINEAR,moderngl.LINEAR); s.ct[i].repeat_x=s.ct[i].repeat_y=False
    def read(s,i,lod=0):
        a=np.frombuffer(s.ct[i].read(),dtype='f4').reshape(s.H,s.W,4); return a
