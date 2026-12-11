"""Scène voxel réaliste (relief, lac, arbres, grottes ouvertes) pour l'aperçu."""
import math, numpy as np, moderngl, sys
from PIL import Image
from harness import *
import scene

def noise2(x, z, seed=0):
    rng = np.random.RandomState(seed)
    g = rng.rand(64, 64)
    def smooth(x, z):
        xi, zi = int(math.floor(x)), int(math.floor(z)); fx, fz = x - xi, z - zi
        fx, fz = fx*fx*(3-2*fx), fz*fz*(3-2*fz)
        a=g[xi%64,zi%64]; b=g[(xi+1)%64,zi%64]; c=g[xi%64,(zi+1)%64]; d=g[(xi+1)%64,(zi+1)%64]
        return (a*(1-fx)+b*fx)*(1-fz)+(c*(1-fx)+d*fx)*fz
    return smooth

def build(N=96, cam=(0,0,0)):
    n1=noise2(0,0,1); n2=noise2(0,0,2)
    H=np.zeros((N,N),int)
    for x in range(N):
        for z in range(N):
            h = 62 + n1(x/14, z/14)*14 + n2(x/5, z/5)*3 - 4
            # lac au centre-nord
            d = math.hypot(x-N*0.5, z-N*0.3)
            h -= max(0, 10 - d*0.5)
            H[x,z] = int(h)
    WATER=62
    quads=[]; trans=[]
    off=np.array([-N/2, 0, -N*0.85])
    def col_for(y, top):
        if y < WATER+1: return (0.85,0.80,0.60,1.0)    # sable
        if y > 74: return (0.55,0.55,0.55,1.0)         # pierre
        return (0.42,0.66,0.30,1.0) if top else (0.52,0.38,0.26,1.0)
    def face(P, Nrm, C, uv=True, lm=(0.03,0.97), id_=0):
        quads.append(([tuple(np.array(p)+off-np.array(cam)) for p in P], Nrm, C, lm, id_))
    for x in range(N):
        for z in range(N):
            h=H[x,z]; y=h+1
            face([(x,y,z),(x,y,z+1),(x+1,y,z+1),(x+1,y,z)],(0,1,0),col_for(h,True))
            for dx,dz,nrm in ((1,0,(1,0,0)),(-1,0,(-1,0,0)),(0,1,(0,0,1)),(0,-1,(0,0,-1))):
                nx,nz=x+dx,z+dz
                nh = H[nx,nz] if 0<=nx<N and 0<=nz<N else 40
                for yy in range(nh+1, h+1):
                    c=col_for(yy, False) if yy<h else col_for(h,False)
                    if dx==1:  P=[(x+1,yy,z+1),(x+1,yy,z),(x+1,yy+1,z),(x+1,yy+1,z+1)]
                    if dx==-1: P=[(x,yy,z),(x,yy,z+1),(x,yy+1,z+1),(x,yy+1,z)]
                    if dz==1:  P=[(x,yy,z+1),(x+1,yy,z+1),(x+1,yy+1,z+1),(x,yy+1,z+1)]
                    if dz==-1: P=[(x+1,yy,z),(x,yy,z),(x,yy+1,z),(x+1,yy+1,z)]
                    face(P,nrm,c)
            if h < WATER:
                y=WATER+0.9
                trans.append(([tuple(np.array(p)+off-np.array(cam)) for p in [(x,y,z),(x,y,z+1),(x+1,y,z+1),(x+1,y,z)]],(0,1,0),(0.25,0.46,0.89,1),(0.03,0.97),10010))
    # arbres
    rng=np.random.RandomState(5)
    for _ in range(14):
        x,z=rng.randint(4,N-4),rng.randint(4,N-4)
        h=H[x,z]
        if h < WATER+1: continue
        for yy in range(h+1,h+6):
            for P,nrm in (([(x+1,yy,z+1),(x+1,yy,z),(x+1,yy+1,z),(x+1,yy+1,z+1)],(1,0,0)),([(x,yy,z),(x,yy,z+1),(x,yy+1,z+1),(x,yy+1,z)],(-1,0,0)),
                          ([(x,yy,z+1),(x+1,yy,z+1),(x+1,yy+1,z+1),(x,yy+1,z+1)],(0,0,1)),([(x+1,yy,z),(x,yy,z),(x,yy+1,z),(x+1,yy+1,z)],(0,0,-1))):
                face(P,nrm,(0.40,0.30,0.20,1))
        for lx in range(-2,3):
            for lz in range(-2,3):
                for ly in range(h+4,h+8):
                    if abs(lx)+abs(lz)+(ly-h-6 if ly>h+6 else 0) > 3: continue
                    X,Z,Y=x+lx,z+lz,ly
                    for P,nrm in (([(X,Y+1,Z),(X,Y+1,Z+1),(X+1,Y+1,Z+1),(X+1,Y+1,Z)],(0,1,0)),([(X+1,Y,Z+1),(X+1,Y,Z),(X+1,Y+1,Z),(X+1,Y+1,Z+1)],(1,0,0)),
                                  ([(X,Y,Z),(X,Y,Z+1),(X,Y+1,Z+1),(X,Y+1,Z)],(-1,0,0)),([(X,Y,Z+1),(X+1,Y,Z+1),(X+1,Y+1,Z+1),(X,Y+1,Z+1)],(0,0,1)),
                                  ([(X+1,Y,Z),(X,Y,Z),(X,Y+1,Z),(X+1,Y+1,Z)],(0,0,-1)),([(X,Y,Z+1),(X,Y,Z),(X+1,Y,Z),(X+1,Y,Z+1)],(0,-1,0))):
                        face(P,nrm,(0.22,0.48,0.16,1),id_=10004)
    # herbes hautes
    for _ in range(300):
        x,z=rng.rand()*N, rng.rand()*N
        h=H[int(x),int(z)]
        if h < WATER+1: continue
        y=h+1
        for P in ([(x-.4,y,z-.4),(x+.4,y,z+.4),(x+.4,y+.8,z+.4),(x-.4,y+.8,z-.4)],[(x-.4,y,z+.4),(x+.4,y,z-.4),(x+.4,y+.8,z-.4),(x-.4,y+.8,z+.4)]):
            face(P,(0,1,0),(0.40,0.70,0.28,1),id_=10001)
    # torche
    face([(N/2-3,70,10),(N/2-2,70,10),(N/2-2,71,10),(N/2-3,71,10)],(0,0,1),(1,0.85,0.4,1),lm=(0.97,0.97),id_=10005)
    return quads, trans, H, off

def geometry_uv(sim, quads):
    data=[]
    uvs=[(0,1),(0,0),(1,0),(1,1)]
    for P,N,C,LM,ID in quads:
        # UV en coordonnées monde (texture 16x16 répétée)
        for i in (0,1,2,0,2,3):
            u,v=uvs[i]
            data+=list(P[i])+[1.0]+list(N)+list(C)+[u,v,0,1]+[LM[0],LM[1],0,1]+[ID,0,0,0]
    return sim.ctx.buffer(np.array(data,dtype='f4'))

def make_texture(sim):
    rng=np.random.RandomState(3)
    t=(0.78+0.22*rng.rand(16,16)).astype('f4')
    img=np.stack([t,t,t,np.ones_like(t)],-1)
    tex=sim.ctx.texture((16,16),4,(img*255).astype('u1').tobytes())
    tex.filter=(moderngl.NEAREST,moderngl.NEAREST)
    return tex

if __name__=="__main__":
    out=sys.argv[1] if len(sys.argv)>1 else "voxel"
    cases=[("jour",50,dict(yaw=15,pitch=-12)),("ciel",40,dict(yaw=60,pitch=18)),("soir",6,dict(yaw=80,pitch=-6)),("matin",8,dict(yaw=-80,pitch=-4)),("nuit",-35,dict(yaw=15,pitch=-12)),("pluie",45,dict(yaw=15,pitch=-12,rain=1.0)),("colline",50,dict(yaw=15,pitch=-22,camY=110.0)),("minuit",-89.5,dict(yaw=15,pitch=20)),("eau",35,dict(yaw=0,pitch=-8,camY=64.6,camZ=-48.0)),("eau2",35,dict(yaw=180,pitch=-22,camY=74.0,camZ=-30.0)),("eau_soir",7,dict(yaw=0,pitch=-6,camY=64.6,camZ=-48.0)),("sous_eau",35,dict(yaw=100,pitch=4,camY=61.0,camZ=-54.0,eyeWater=1)),("sous_eau_haut",35,dict(yaw=100,pitch=50,camY=60.0,camZ=-54.0,eyeWater=1)),("lune",-35,dict(yaw=-106.6,pitch=28)),("soleil",35,dict(yaw=73.4,pitch=28)),("soleil_bas",4,dict(yaw=88,pitch=2)),("eau_soleil",6,dict(yaw=86,pitch=-5,camY=64.6,camZ=-48.0)),("orage_nuit",-35,dict(yaw=15,pitch=-12,rain=1.0))]
    sel=sys.argv[2:] or [c[0] for c in cases]
    for name,el,kw in cases:
        if name not in sel: continue
        sim=Sim(800,450,shadowRes=2048)
        sim.white=make_texture(sim)
        camW=(0.0,kw.pop("camY",78.0),kw.pop("camZ",0.0))
        q,t,H,off=build(cam=(0,0,0))
        orig_build=scene.build_scene
        scene.build_scene=lambda: ([scene.w2p(x) for x in q],[scene.w2p(x) for x in t])
        scene.CAM=np.array(camW)
        geo=sim.geometry
        sim.geometry=lambda qs: geometry_uv(sim,qs)
        r=scene.render(sim,el,frames=int(__import__("os").environ.get("PF","12")),cam=camW,out=f"/tmp/claude-0/s/311072928033/scratchpad/{out}_{name}.png",**kw)
        print(name,"NaN",r[0],"moy",round(r[1],3),"expo",round(r[2],3))
