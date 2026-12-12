import sys, math, numpy as np, moderngl
from PIL import Image
from harness import *

def box(x0,y0,z0,x1,y1,z1,col,lm=(0.03,0.97),id_=0):
    q=[]
    P=lambda *a: a
    q.append(([(x0,y1,z0),(x0,y1,z1),(x1,y1,z1),(x1,y1,z0)],(0,1,0),col,lm,id_))
    q.append(([(x0,y0,z1),(x0,y0,z0),(x1,y0,z0),(x1,y0,z1)],(0,-1,0),col,lm,id_))
    q.append(([(x0,y0,z1),(x1,y0,z1),(x1,y1,z1),(x0,y1,z1)],(0,0,1),col,lm,id_))
    q.append(([(x1,y0,z0),(x0,y0,z0),(x0,y1,z0),(x1,y1,z0)],(0,0,-1),col,lm,id_))
    q.append(([(x1,y0,z1),(x1,y0,z0),(x1,y1,z0),(x1,y1,z1)],(1,0,0),col,lm,id_))
    q.append(([(x0,y0,z0),(x0,y0,z1),(x0,y1,z1),(x0,y1,z0)],(-1,0,0),col,lm,id_))
    return q

CAM=np.array([0.0,70.0,0.0])
def w2p(q):  # monde -> espace joueur
    P,N,C,LM,ID=q
    return ([tuple(np.array(p)-CAM) for p in P],N,C,LM,ID)

def build_scene():
    opaque=[]; trans=[]
    grass=(0.45,0.62,0.30,1.0); dirt=(0.45,0.33,0.22,1.0); stone=(0.5,0.5,0.5,1.0); sand=(0.85,0.8,0.6,1.0)
    opaque+=box(-200,60,-30,200,64,40,grass)            # terre ferme devant
    opaque+=box(-200,52,-400,200,56,-30,sand)           # fond de l'eau
    opaque+=box(-200,56,-400,-60,66,-30,grass)          # rive gauche
    for i,(x,z,h) in enumerate([(-6,-12,4),(5,-18,7),(14,-9,3),(-15,-22,9)]):
        opaque+=box(x,64,z,x+2,64+h,z+2,stone)
    opaque+=box(20,56,-120,40,90,-100,stone)            # falaise dans l'eau (reflet)
    opaque+=box(-3,64,-6,-2,66,-5,(1,0.8,0.4,1),(0.97,0.97),10006) # "torche"
    # arbre
    opaque+=box(8,64,-26,9,70,-25,(0.4,0.28,0.18,1))
    opaque+=box(5,68,-29,12,73,-22,(0.25,0.5,0.2,1),(0.03,0.97),10004)
    # eau
    trans.append(([(-60,63.9,-30),(-60,63.9,-400),(200,63.9,-400),(200,63.9,-30)],(0,1,0),(0.2,0.4,0.9,1),(0.03,0.97),10010))
    # vitre teintée rouge devant la caméra à droite, devant l'eau
    trans.append(([(6,64,-28),(12,64,-28),(12,70,-28),(6,70,-28)],(0,0,1),(0.9,0.2,0.2,0.5),(0.03,0.97),10011))
    return [w2p(q) for q in opaque],[w2p(q) for q in trans]

def render(sim, sunEl, frames=6, cam=(0.0,70.0,0.0), yawSpeed=0.0, yaw=0.0, pitch=-8.0, eyeWater=0, out="out.png", rain=0.0):
    W,H=sim.W,sim.H
    fwd=(math.sin(math.radians(yaw))*math.cos(math.radians(pitch)), math.sin(math.radians(pitch)), -math.cos(math.radians(yaw))*math.cos(math.radians(pitch)))
    MV=lookdir(fwd); MVi=np.linalg.inv(MV)
    P=perspective(70,W/H,0.05,768.0); Pi=np.linalg.inv(P)
    spr=math.radians(-25.0); a=math.radians(sunEl)
    # trajectoire du soleil (est-ouest), inclinée
    sunW=np.array([math.cos(a), math.sin(a)*math.cos(spr), -math.sin(a)*math.sin(spr)]); sunW/=np.linalg.norm(sunW)
    moonW=-sunW
    lightW = sunW if sunW[1]>0 else moonW
    SMV = lookdir(-lightW, up=(0,0,1) if abs(lightW[1])>0.99 else (0,1,0)) @ trans(0,0,0)
    SMV = trans(0,0,-100) @ SMV
    SP = ortho(-160,160,-160,160,0.05,256)
    global CAM
    CAM=np.array(cam)
    opaque,translucent=build_scene()
    sim.gop=sim.geometry(opaque); sim.gtr=sim.geometry(translucent)
    prevMV=None
    for f in range(frames):
        sim.time+=1/60; sim.frame+=1
        if yawSpeed:
            yw=yaw+yawSpeed*f
            fwd=(math.sin(math.radians(yw))*math.cos(math.radians(pitch)), math.sin(math.radians(pitch)), -math.cos(math.radians(yw))*math.cos(math.radians(pitch)))
            MV=lookdir(fwd); MVi=np.linalg.inv(MV)
        pMV = MV if prevMV is None else prevMV
        prevMV = MV
        tov=lambda d: (MV[:3,:3]@d*100).tolist()
        NM=gl(MV[:3,:3])
        sim.U=dict(gbufferModelView=gl(MV),gbufferModelViewInverse=gl(MVi),gbufferProjection=gl(P),gbufferProjectionInverse=gl(Pi),
            gbufferPreviousModelView=gl(pMV),gbufferPreviousProjection=gl(P),shadowModelView=gl(SMV),shadowProjection=gl(SP),
            shadowModelViewInverse=gl(np.linalg.inv(SMV)),
            sunPosition=tuple(tov(sunW)),moonPosition=tuple(tov(moonW)),shadowLightPosition=tuple(tov(lightW)),
            cameraPosition=tuple(CAM),previousCameraPosition=tuple(CAM),fogColor=(0.7,0.8,1.0),skyColor=(0.5,0.7,1.0),
            frameTimeCounter=sim.time,frameTime=0.4,rainStrength=rain,wetness=rain,viewWidth=float(W),viewHeight=float(H),
            near=0.05,far=float(__import__("os").environ.get("PREVIEW_FAR","192")),nightVision=0.0,blindness=0.0,worldTime=6000,isEyeInWater=eyeWater,frameCounter=sim.frame,
            heldBlockLightValue=0,heldBlockLightValue2=0,eyeBrightnessSmooth=(0,240),rainBiome=1.0,renderStage=0,
            darknessFactor=0.0,entityColor=(0,0,0,0),entityId=0,blockEntityId=0,currentRenderedItemId=0)
        ctx=sim.ctx
        # ---- shadow ----
        sfbo1=ctx.framebuffer(depth_attachment=sim.sdepth1); sfbo1.use(); ctx.viewport=(0,0,sim.SR,sim.SR); sfbo1.clear(depth=1.0)
        sim.draw("shadow",sim.gop,None,{"h_MV":gl(SMV),"h_P":gl(SP)})
        sfbo=ctx.framebuffer(color_attachments=[sim.scol],depth_attachment=sim.sdepth); sfbo.use(); sfbo.clear(1,1,1,1,depth=1.0)
        sim.draw("shadow",sim.gop,None,{"h_MV":gl(SMV),"h_P":gl(SP)})
        sim.draw("shadow",sim.gtr,None,{"h_MV":gl(SMV),"h_P":gl(SP)})
        ctx.viewport=(0,0,W,H)
        # ---- prepare ----
        sim.ct[8]=ctx.texture((W,H),4,dtype='f4')
        sim.fullscreen("prepare")
        sim.fullscreen("prepare1")
        # ---- gbuffers opaques ----
        for i in (0,1,2,3):
            sim.ct[i]=ctx.texture((W,H),4,dtype='f4'); sim.ct[i].filter=(moderngl.LINEAR,moderngl.LINEAR)
        gfbo=ctx.framebuffer(color_attachments=[sim.ct[i] for i in (0,1,2,3)],depth_attachment=sim.depth); gfbo.use(); gfbo.clear(0,0,0,0,depth=1.0)
        NM=gl(MV[:3,:3])
        sim.draw("gbuffers_terrain",sim.gop,None,{"h_MV":gl(MV),"h_P":gl(P),"h_NM":NM})
        d1=ctx.framebuffer(depth_attachment=sim.depth1); d1.use(); d1.clear(depth=1.0)
        sim.draw("gbuffers_terrain",sim.gop,None,{"h_MV":gl(MV),"h_P":gl(P),"h_NM":NM})
        # ---- deferred ----
        sim.fullscreen("deferred")
        sim.fullscreen("deferred1")
        # ---- translucides ----
        tfbo=ctx.framebuffer(color_attachments=[sim.ct[0],sim.ct[1]],depth_attachment=sim.depth); tfbo.use()
        sim.draw("gbuffers_water",sim.gtr,None,{"h_MV":gl(MV),"h_P":gl(P),"h_NM":NM},blend=True)
        # ---- composites ----
        sim.fullscreen("composite")
        sim.fullscreen("composite1")
        sim.fullscreen("composite2")
        sim.ct[0].build_mipmaps(); sim.ct[0].filter=(moderngl.LINEAR_MIPMAP_LINEAR,moderngl.LINEAR)
        sim.fullscreen("composite3")
        hdr=sim.read(0)
        sim.fullscreen("final")
    img=sim.read(0)
    bad=np.isnan(img).sum()+np.isinf(img).sum()
    Image.fromarray((np.clip(img[::-1,:,:3],0,1)*255).astype('u1')).save(out)
    expo=np.frombuffer(sim.ct[5].read(),dtype='f4')[0]
    return bad, float(np.nanmean(img[...,:3])), expo, float(np.isnan(hdr).sum())

if __name__=="__main__":
    sim=Sim(640,360)
    import sys
    cases=[("midi",60,{}),("coucher",4,{"yaw":-75}),("nuit",-40,{}),("pluie",50,{"rain":1.0}),
           ("sous_eau",50,{"eyeWater":1,"pitch":12,"cam":(0.0,60.0,-50.0)}),
           ("vitre",40,{"cam":(9.0,66.5,-20.0),"pitch":-12,"yaw":0}),
           ("sous_eau_haut",50,{"eyeWater":1,"pitch":70,"cam":(0.0,60.0,-50.0)}),
           ("caustiques",55,{"cam":(100.0,67.0,-200.0),"pitch":-55}),
           ("reflet",20,{"cam":(30.0,66.0,-40.0),"pitch":-6,"yaw":10})]
    if len(sys.argv)>1: cases=[c for c in cases if c[0] in sys.argv[1:]]
    for name,el,kw in cases:
        sim.time=100.0
        r=render(sim,el,frames=8,out=f"{name}.png",**kw)
        print(name,"NaN/inf final:",r[0],"moyenne:",round(r[1],3),"exposition:",round(r[2],3),"NaN HDR:",r[3])
