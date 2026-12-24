"""Fertige Hand für das Spiel: assets/hands/ und data/hand_echt.json."""
import sys; import numpy as np, json, struct, rig
from PIL import Image
import os; G=os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','..',''); SC=1.08; WZ=.060
d=np.load('low.npz'); V=(d['v']+[0,0,WZ])*SC; N=d['n']; F=d['f']; T=(d['T']+[0,0,WZ])*SC; W=d['w']; ELB=.3327
z=V[:,2]; k=(ELB+.004-.05)/(z.max()-.05); V[:,2]=np.where(z>.05,.05+(z-.05)*k,z)
# Unterarm gerade entlang +Z legen und zum Ellbogen hin nicht dicker als ein Ärmel verträgt
zs=np.linspace(0,ELB,24); cen=np.array([[(V[abs(V[:,2]-q)<.012][:,i].max()+V[abs(V[:,2]-q)<.012][:,i].min())/2 for i in(0,1)] for q in zs]); cen[-3:]=cen[-4]
hw=np.array([np.hypot(*(V[abs(V[:,2]-q)<.012][:,:2]-c).T).max() for q,c in zip(zs,cen)]); hw[-3:]=hw[-4]
a=np.clip((V[:,2]-.0)/.06,0,1); a=a*a*(3-2*a)
c0=cen[1]
for i in(0,1): V[:,i]-=np.where(V[:,2]>0,a*(np.interp(V[:,2],zs,cen[:,i])-0*c0[i]),0)
tgt=np.interp(zs,[0,.05,.12,.2,.333],[.036,.0335,.040,.046,.048]); s=np.interp(V[:,2],zs,np.minimum(1,tgt/hw)); s=np.where(V[:,2]>.0,1+(s-1)*a,1); V[:,:2]*=s[:,None]
# Kräftiger (Rückmeldung des Spielers: „einen Ticken dicker“): jedes Glied um seine Achse, Handteller breiter und dicker, die Finger rücken mit
FINGER,THUMB,PALM_W,PALM_T,WRIST=1.13,1.10,1.06,1.10,1.09
D=np.zeros_like(V); T2=T.copy()
for c in range(5):
    k=FINGER if c<4 else THUMB; side=np.array([T[c,0,0]*(PALM_W-1),0,0]) if c<4 else np.array([T[c,1,0]*(PALM_W-1)*.6,0,0]); T2[c]+=side
    for j in range(3):
        ax=T[c,j+1]-T[c,j]; ax/=np.linalg.norm(ax); r=V-T[c,j]; r=r-(r@ax)[:,None]*ax; r=r*(1.045 if c==4 and j==0 else k)-r
        D+=W[:,1+3*c+j:2+3*c+j]*(r+side)
g=np.clip(-V[:,2]/.03,0,1); g=g*g*(3-2*g); wx=WRIST+(PALM_W-WRIST)*g; wy=WRIST+(PALM_T-WRIST)*g
mid=np.interp(-V[:,2],[0,.03,.05,.07,.09],[0]+[np.mean([V[(abs(V[:,2]+q)<.004)&(abs(V[:,0])<.015)][:,1].min(),V[(abs(V[:,2]+q)<.004)&(abs(V[:,0])<.015)][:,1].max()]) for q in(.03,.05,.07,.085)])
D+=W[:,:1]*np.stack([V[:,0]*(wx-1),(V[:,1]-mid)*(wy-1),0*V[:,0]],1)
V=V+D; T=T2
rad=[]
for c in range(5):
    row=[]
    for j in range(3):
        B=rig.basis(T[c,j],T[c,j+1]); L=(V-T[c,j])@B; ln=np.linalg.norm(T[c,j+1]-T[c,j]); m=(W[:,1+3*c+j]>.6)&(-L[:,2]>ln*.3)&(-L[:,2]<ln*.8)&(L[:,1]<0)
        row.append(round(float(np.percentile(np.hypot(L[m,0],L[m,1]),50)),5) if m.sum()>5 else .012)
    rad.append(row)
prof=[]
for i in range(9):
    zz=ELB*i/8; m=(abs(V[:,2]-max(zz,.02))<.012); prof.append([round(zz,4),round(float(np.hypot(V[m,0],V[m,1]).max()),4)])
    m2=abs(V[:,2]-zz)<.006; print('Schnitt',round(zz,3),V[m2][:,:2].min(0).round(4),V[m2][:,:2].max(0).round(4))
for zz in(-.03,-.05,-.07): m=(abs(V[:,2]-zz)<.004)&(abs(V[:,0])<.015); print('Handteller',zz,V[m,1].min().round(4),V[m,1].max().round(4), 'breit',V[abs(V[:,2]-zz)<.004][:,0].min().round(3),V[abs(V[:,2]-zz)<.004][:,0].max().round(3))
o=np.argsort(-W,1)[:,:3]; w=np.take_along_axis(W,o,1); w/=w.sum(1,keepdims=True)
F=F[:,[0,2,1]]     # Godot: Vorderseite im Uhrzeigersinn
f32=lambda a:np.asarray(a,'<f4').tobytes()
uv=d['uv'].copy(); uv[:,1]=1-uv[:,1]
with open(G+'assets/hands/hand_echt.bin','wb') as f:
    f.write(struct.pack('<ii',len(V),len(F))); f.write(f32(V)); f.write(f32(N)); f.write(f32(np.c_[d['t'],d['tw']])); f.write(f32(uv)); f.write(np.asarray(o,'<i4').tobytes()); f.write(f32(w)); f.write(np.asarray(F,'<i4').tobytes())
json.dump({"source":"Blender Studio Human Base Meshes, CC0","mesh":"res://assets/hands/hand_echt.bin","elbow_z":ELB,"chains":np.round(T,5).tolist(),"profile":prof,"radii":rad},open(G+'data/hand_echt.json','w'),separators=(',',':'))
Image.open('farbe.png').save(G+'assets/hands/haut_farbe.webp',quality=93,method=6)
Image.open('normal.png').save(G+'assets/hands/haut_normal.webp',lossless=True); Image.open('orm.png').resize((1024,1024),Image.LANCZOS).save(G+'assets/hands/haut_orm.webp',quality=92)
print(np.round(T*1000).tolist(),rad,prof)
