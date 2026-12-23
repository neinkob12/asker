"""Hauttexturen: Farbe, Normalen, Rauheit/Mulden. Aufruf: bake.py [Größe]"""
import sys,time; import numpy as np, rig, numba as nb, scipy.sparse as sp
from scipy.spatial import cKDTree
from scipy.ndimage import distance_transform_edt, gaussian_filter
from PIL import Image
S=int(sys.argv[1]) if len(sys.argv)>1 else 2048; t0=time.time()
src=np.load('hand_src.npz'); r=np.load('rest.npz'); Q,T,q,W=r['Q'],r['T'],r['q'],r['W']
SC=1.05
def uvmap(uv):
    o=uv.copy(); fore=uv.reshape(-1,uv.shape[-2],2)[:,:,0].mean(1)>=3 if uv.ndim==3 else uv[:,0]>=3
    o[...,0]-=2; f=o[fore]; f[...,0]=.60+(f[...,0]-1.25)*.62; f[...,1]=.68+(f[...,1]-.02)*.60; o[fore]=f; return o
uv3=uvmap(src['uv3'])
def nrm(P,q):
    n=np.zeros_like(P); f=np.cross(P[q[:,2]]-P[q[:,0]],P[q[:,3]]-P[q[:,1]])
    for k in range(4): np.add.at(n,q[:,k],f)
    return n/np.linalg.norm(n,axis=1,keepdims=True)
N=nrm(Q,q)
E=np.concatenate([q[:,[0,1]],q[:,[1,2]],q[:,[2,3]],q[:,[3,0]]]); n=len(Q); A=sp.coo_matrix((np.ones(2*len(E)),(np.r_[E[:,0],E[:,1]],np.r_[E[:,1],E[:,0]])),shape=(n,n)).tocsr(); A.data[:]=1
Dm=sp.diags(1/np.asarray(A.sum(1)).ravel())@A; H=((Dm@Q-Q)*N).sum(1)*1e3
# Mulden großräumig: Krümmung über mehrere Ringe
Qs=Q.copy()
for _ in range(25): Qs=Dm@Qs
cav=((Qs-Q)*N).sum(1)*1e3
NAIL=[(-1.2,15.4,4.7,5.5,0),(-1.3,16.8,5.2,6.2,0),(.3,17.5,4.9,6.4,0),(.1,9.5,3.85,4.7,0),(-.6,15.5,5.7,6.7,40)]
def nloc(P,c):
    B=rig.basis(T[c,2],T[c,3]); th=np.radians(NAIL[c][4]); return (P-T[c,2])@B@np.array([[np.cos(th),-np.sin(th),0],[np.sin(th),np.cos(th),0],[0,0,1]])*1e3
tri=np.concatenate([q[:,[0,1,2]],q[:,[0,2,3]]]); tuv=np.concatenate([uv3[:,[0,1,2]],uv3[:,[0,2,3]]])
@nb.njit(cache=True)
def raster(tuv,S):
    idx=np.full((S,S),-1,np.int32); ba=np.zeros((S,S,2),np.float32)
    for t in range(len(tuv)):
        x=tuv[t,:,0]*S-.5; y=(1-tuv[t,:,1])*S-.5
        d=(x[1]-x[0])*(y[2]-y[0])-(x[2]-x[0])*(y[1]-y[0])
        if abs(d)<1e-12: continue
        for i in range(max(0,int(np.floor(y.min()))),min(S,int(np.ceil(y.max()))+1)):
            for j in range(max(0,int(np.floor(x.min()))),min(S,int(np.ceil(x.max()))+1)):
                b=((j-x[0])*(y[2]-y[0])-(x[2]-x[0])*(i-y[0]))/d; c=((x[1]-x[0])*(i-y[0])-(j-x[0])*(y[1]-y[0]))/d
                if b>-1e-3 and c>-1e-3 and b+c<1.001: idx[i,j]=t; ba[i,j,0]=b; ba[i,j,1]=c
    return idx,ba
idx,ba=raster(tuv,S); ok=idx>=0; I=idx[ok]; b=ba[ok]; bw=np.stack([1-b[:,0]-b[:,1],b[:,0],b[:,1]],1); V=tri[I]
print('Texel',ok.sum(),time.time()-t0)
ip=lambda f:(f[V]*(bw[...,None] if f.ndim==2 else bw)).sum(1)
P=ip(Q); Nn=ip(N); Nn/=np.linalg.norm(Nn,axis=1,keepdims=True); cv=ip(cav); Hh=ip(H); Wt=ip(W)
mm=P*1e3
# ---------- Rauschen
@nb.njit(parallel=True,cache=True)
def vnoise(p,seed):
    o=np.empty(len(p),np.float32)
    for k in nb.prange(len(p)):
        a=0.; ix=int(np.floor(p[k,0])); iy=int(np.floor(p[k,1])); iz=int(np.floor(p[k,2])); fx=p[k,0]-ix; fy=p[k,1]-iy; fz=p[k,2]-iz
        ux=fx*fx*fx*(fx*(fx*6-15)+10); uy=fy*fy*fy*(fy*(fy*6-15)+10); uz=fz*fz*fz*(fz*(fz*6-15)+10)
        for i in range(2):
            for j in range(2):
                for l in range(2):
                    h=((ix+i)*73856093)^((iy+j)*19349663)^((iz+l)*83492791)^(seed*2654435761&0x7fffffff); h&=0x7fffffff; h=((h^(h>>13))*1274126177)&0x7fffffff; h^=h>>16
                    g1=(h&1023)/511.5-1; g2=((h>>10)&1023)/511.5-1; g3=((h>>20)&1023)/511.5-1
                    a+=(ux if i else 1-ux)*(uy if j else 1-uy)*(uz if l else 1-uz)*(g1*(fx-i)+g2*(fy-j)+g3*(fz-l))
        o[k]=a*1.5
    return o
def fbm(p,f,o=4,s=1): return sum(vnoise(p*f*2**i,s+i*7)*.5**i for i in range(o))
ss=rig.smooth
# ---------- Koordinaten je Finger
D=np.full(len(P),9.); Fi=np.zeros(len(P),int)
near=np.argmin(np.load('fr.npz')['Ds'],0); 
votes=np.stack([ip((near==c).astype(float)) for c in range(5)],1); Fi=votes.argmax(1)
h=np.zeros(len(P)); crease=np.zeros(len(P)); red=np.zeros(len(P)); dors=np.zeros(len(P)); fw=1-Wt[:,0]
warp=np.stack([fbm(mm,.12,2,s) for s in(3,5,9)],1)
g=lambda x,s: np.exp(-(x/s)**2)
def line(d,w): return np.exp(-(d/w)**2)
rng=np.random.default_rng(7)
nl=np.zeros(len(P)); nd=np.full(len(P),9.)      # Nagel: gerundetes Rechteck, hinten rund, vorn flach gebogen; nd = Abstand zum Rand
for c in range(5):
    L=nloc(P,c); cx,ct,hx,ht,_=NAIL[c]; m=(Fi==c)&(L[:,1]>-1.0); x=(L[m,0]-cx); tt=-L[m,2]-ct; hw=hx*np.clip(1+.05*tt/ht,.8,1.1)
    qx=np.abs(x)/hw; qt=np.where(tt<0,-tt/ht,tt/(ht*1.0)+.16*qx**2); e=np.where(tt<0,2.7,5.); f=(qx**e+np.clip(qt,0,None)**e)**(1/e)
    d=(f-1)*hx; nd[m]=d; nl[m]=ss(d,.22,-.22)
for c in range(5):
    m=Fi==c
    for j in range(3):
        # Rahmen des Gelenks
        d0=T[c,j]-T[c,j-1] if j else T[c,1]-T[c,0]; d1=T[c,j+1]-T[c,j]; ax=d0/np.linalg.norm(d0)+d1/np.linalg.norm(d1); ax/=np.linalg.norm(ax)
        B=rig.basis(np.zeros(3),ax) 
        if c==4: th=np.radians(40); B=B@np.array([[np.cos(th),-np.sin(th),0],[np.sin(th),np.cos(th),0],[0,0,1]])
        L=(P[m]-T[c,j])@B*1e3; x,y,t=L[:,0],L[:,1],-L[:,2]; nb_=Nn[m]@B; ny=nb_[:,1]; R=np.hypot(x,y).mean() if False else 8.
        wx=warp[m]
        if j==0:
            if c<4: red[m]+=.75*g(t+1,8)*g(x,8)*ss(ny,.3,.8)
            else: red[m]+=.3*g(t,9)*ss(ny,.2,.8)
            if c<4:   # Beugefalte am Fingeransatz (Innenseite, etwa 20 mm vor dem Knöchel)
                for off,dp in((21.5 if c<3 else 18,.42),(24.2 if c<3 else 20.3,.25)):
                    d=t-off+wx[:,0]*1.6-.02*x*x; k=line(d,.42)*ss(-ny,-.15,.35); h[m]-=dp*k; crease[m]+=k*dp*1.6
            continue
        size=(1.0 if j==1 else .72)*(1.15 if c==4 else 1)*(.85 if c==3 else 1)
        # Rücken: Ovale Falten um das Gelenk
        top=ss(ny,.12,.6); nl_=9 if j==1 else 6
        env=g(t,(7.0 if j==1 else 4.2)*size)*top*(.6 if c==4 and j==1 else 1)
        red[m]+=(.95 if j==1 else .6)*g(t,7.5*size)*ss(ny,.1,.7)
        off=np.linspace(-1,1,nl_)*(7.4 if j==1 else 4.0)*size
        for i,o in enumerate(off):
            jit=rng.uniform(-.35,.35); bend=np.sign(o)*(.028+.012*abs(o)/7)*x*x
            d=t-(o+jit)+bend*(-1)+wx[:,1]*2.0+wx[:,2]*1.0*np.sin(x*.8+i)
            ext=g(x+rng.uniform(-1.2,1.2),(5.8-.35*abs(o))*size); wd=rng.uniform(.26,.42); dp=(.25-.016*abs(o))*(1 if j==1 else .7)
            k=line(d,wd)*ext*env**.35*top; h[m]-=dp*k; crease[m]+=k*dp*1.5
            h[m]+=.10*line(d-.85,.75)*ext*top
        # Innenseite: tiefe Beugefalten
        bot=ss(-ny,-.2,.3)
        for off,dp in(((-.7,.50),(1.7,.34),(3.6,.13)) if j==1 and c<4 else ((0.,.46),(2.0,.14))):
            d=t-off*size+wx[:,0]*1.3+.012*x*x; k=line(d,.40)*bot*ss(np.abs(x),14,10)*(.4 if c==4 and j==1 else 1); h[m]-=dp*k; crease[m]+=k*dp*1.6
        h[m]+=.12*g(t-6,3)*bot
# Handteller: Linien aus Punkten (x,z in mm), auf die Innenseite projiziert
pal=ss(-Nn[:,1],-.25,.2)*ss(Wt[:,1:].max(1),1.01,.55)
def poly(pts,w,dp,extra=1.6):
    global h,crease
    p=np.array(pts,float); tt=np.linspace(0,1,len(p)); f=np.linspace(0,1,900); 
    from scipy.interpolate import CubicSpline
    c=CubicSpline(tt,p)(f); dd,ii=cKDTree(c).query(np.stack([mm[:,0]+warp[:,0]*.9,mm[:,2]+warp[:,1]*.9],1)); s=f[ii]; k=line(dd,w*(1-.45*s))*pal*ss(s,0,.1)*ss(s,1,.85)
    h-=dp*k; crease+=k*dp*extra
Z=T[:4,0,2]*1e3; X=T[:4,0,0]*1e3
poly([(X[0]-9,Z[0]+16),(X[0]+9,Z[0]+22),(X[1]+3,Z[1]+36),(X[1]+4,Z[1]+56),(X[1]-1,Z[1]+74)],.55,.55)          # Lebenslinie
poly([(X[0]-8,Z[0]+13),(X[1]-3,Z[1]+20),(X[2],Z[2]+30),(X[3]-1,Z[3]+42)],.5,.45)                             # Kopflinie
poly([(X[3]+10,Z[3]+17),(X[2]+4,Z[2]+13),(X[1]+4,Z[1]+6),(X[1]-7,Z[1]-6)],.5,.45)                             # Herzlinie
poly([(X[1]+4,Z[1]+72),(X[1]+7,Z[1]+45),(X[1]+5,Z[1]+15)],.4,.18)
for z0,dp in((-61,.35),(-57,.28)):                                                                             # Handgelenk innen
    d=mm[:,2]-z0+warp[:,0]*2+.004*mm[:,0]**2; k=line(d,.45)*ss(-Nn[:,1],0,.5); h-=dp*k; crease+=k*dp*1.3
# Adern auf dem Handrücken: Kurven in (x,z)
vein=np.zeros(len(P)); ds=ss(Nn[:,1],.35,.8)
VE=[[(X[2]+10,Z[2]-6),(X[2]+9,Z[2]+14),(X[2]+4,Z[2]+34),(X[2]+6,Z[2]+58),(X[2]+2,Z[2]+90),(X[2]+8,Z[2]+130)],
    [(X[1]+11,Z[1]-4),(X[1]+10,Z[1]+16),(X[2]+5,Z[2]+32)],
    [(X[0]+11,Z[0]-2),(X[0]+9,Z[0]+18),(X[1]+1,Z[1]+38),(X[1]-4,Z[1]+62),(X[1]-14,Z[1]+88),(X[1]-20,Z[1]+125)],
    [(X[1]+1,Z[1]+38),(X[2]-3,Z[2]+46),(X[2]+5,Z[2]+60)],
    [(X[3]+2,Z[3]+16),(X[2]+9,Z[2]+30),(X[2]+5,Z[2]+44)]]
from scipy.interpolate import CubicSpline
for i,p in enumerate(VE):
    p=np.array(p,float); f=np.linspace(0,1,1200); c=CubicSpline(np.linspace(0,1,len(p)),p)(f) if len(p)>2 else p
    wob=np.stack([np.sin(f*13+i*2)*.8+np.sin(f*23+i)*.35,0*f],1); dd,ii=cKDTree(c+wob).query(mm[:,[0,2]]); s=f[ii]
    vein=np.maximum(vein,np.exp(-(dd/1.45)**2)*ss(s,0,.14)*ss(s,1,.88)*(1 if i in(0,2) else .75))
vein*=ds*(1-ss(fw,.2,.6)); vein*=.75+.5*vnoise(mm*.09,31)
h+=.5*vein
# Feinrelief: Hautfelderung (Zellen), Runzeln quer auf Fingerrücken, Poren
pts=mm[rng.choice(len(mm),min(len(mm),160000),replace=False)]
def cells(sz,seed):
    # ausgedünnte Punkte mit ungefähr gleichem Abstand
    key=np.floor(pts/sz).astype(int); _,u=np.unique(key,axis=0,return_index=True); c=pts[u]; d,_=cKDTree(c).query(mm+warp*.5,k=2,workers=-1); return np.clip((d[:,1]-d[:,0])/(sz*.55),0,1)
c1=cells(1.05,1); c2=cells(.55,2); palm=ss(-Nn[:,1],-.1,.4); back=1-palm; notnail=1-ss(nl,.3,.7)
print('Zellen',time.time()-t0)
h+=(-.05*(1-c1)**2-.022*(1-c2)**2)*back*notnail+(-.035*(1-c2)**2)*palm
h+=.035*fbm(mm*np.array([.45,.8,1.5]),.9,3,11)*back*notnail
h+=.10*fbm(mm,.16,3,21)*notnail
pore=np.clip(vnoise(mm*1.9,41)-.42,0,1); h-=.12*pore*back
# Papillarleisten auf den Kuppen: Wirbel
for c in range(5):
    L=nloc(P,c); m=(Fi==c)&(Nn[:,1]<.2)&(-L[:,2]>4)
    rr=np.hypot(L[m,0]*1.25,(-L[m,2]-NAIL[c][1]+1)*.95)+warp[m,0]*2.5; h[m]+=.018*np.sin(rr*2*np.pi/.62)*palm[m]
# Nägel: Längsrillen, freier Rand, Möndchen
lun=np.zeros(len(P)); free=np.zeros(len(P))
for c in range(5):
    L=nloc(P,c); cx,ct,hx,ht,_=NAIL[c]; m=(Fi==c); u=(L[:,0]-cx)/hx; tt=(-L[:,2]-ct)/ht
    lun[m]=(ss(np.hypot(u*1.25,(tt+1.02)*(1.35 if c<4 else 1.15)),.78,.62))[m]*(1.0 if c in(4,) else .75 if c<2 else .5)
    free[m]=ss(tt-.13*(1-u*u),.80,.90)[m]; h[m]+=(.012*vnoise(np.stack([L[:,0]*2.2,0*u,L[:,2]*.05],1),51)*nl)[m]
nk=ss(nl,.35,.65)
h_mm=h*(1-nk)+h*nk*.5
# ---------- Farbe (linear gerechnet ab sRGB)
lin=lambda c:np.where(np.array(c)<=.04045,np.array(c)/12.92,((np.array(c)+.055)/1.055)**2.4)
base=lin([.80,.605,.485]); pc=lin([.86,.645,.555]); rc=lin([.80,.44,.36]); vc=lin([.60,.545,.50]); yc=lin([.80,.62,.44])
mix=lambda a,b,t:a+(b-a)*np.clip(t,0,1)[:,None]
col=np.repeat(base[None],len(P),0); n1=fbm(mm,.05,4,61); n2=fbm(mm,.22,4,71); n3=fbm(mm,.9,3,81)
col=mix(col,pc,palm*.85); col=mix(col,yc,ss(n1,.0,.5)*.35*back)
tipr=np.zeros(len(P))
for c in range(5): L=nloc(P,c); m=Fi==c; tipr[m]=ss(-L[:,2],2,NAIL[c][1]+4)[m]
col=mix(col,rc,np.clip(red,0,1)*.34*(1+n1*.5)); col=mix(col,rc,tipr*(.30+.12*palm)); col=mix(col,rc,ss(fbm(mm,.10,3,72),.0,.55)*.17); col=mix(col,rc,palm*(.16+.16*ss(fbm(mm,.10,2,91),-.2,.4)))
col=mix(col,vc,vein*.34)
col*=(1+.07*n3+.06*n2)[:,None]
col*=(1-.10*(1-c1)**2*back*notnail)[:,None]
col=mix(col,lin([.52,.235,.17]),np.clip(crease,0,1)*.55)
col*=(1-.16*np.clip(pore*3,0,1)*back)[:,None]
# Mulden dunkler und rötlicher
cc=np.clip(cv/1.6,0,1)*np.clip(.25+votes.max(1)*fw,0,1); col*=(1-cc[:,None]*np.array([.16,.30,.33]))
# Leberflecken
sp_=pts[rng.choice(len(pts),26,replace=False)]; dd,ii=cKDTree(sp_).query(mm); rad=rng.uniform(.35,.8,26)[ii]; col=mix(col,lin([.42,.25,.17]),ss(dd,rad*1.25,rad*.7)*.55*back*notnail)
# Nagel
bed=lin([.845,.62,.535]); nc=np.repeat(bed[None],len(P),0); nc*=(1+.05*n3)[:,None]; nc=mix(nc,lin([.90,.745,.67]),lun*.5); nc=mix(nc,lin([.90,.80,.70]),free*.62)
edge=np.exp(-((nd-.15)/.38)**2); col=mix(col,nc,nk); col=mix(col,lin([.50,.24,.18]),edge*.30)
srgb=lambda c:np.where(c<=.0031308,c*12.92,1.055*np.clip(c,0,None)**(1/2.4)-.055)
# ---------- Normalen im Tangentenraum der groben Hand
q1=src['q2']; uv1=uvmap(src['uv2']); fr=np.load('fr.npz'); P1=(src['v2']-fr['wr'])@fr['R']
P3=(src['v3']-fr['wr'])@fr['R']; dd,nn=cKDTree(P3).query(P1); print('L1->L3 Abstand max mm',dd.max()*1e3); Q1=Q[nn]; N1=N[nn]; W1=W[nn]
t1=np.concatenate([q1[:,[0,1,2]],q1[:,[0,2,3]]]); u1=np.concatenate([uv1[:,[0,1,2]],uv1[:,[0,2,3]]])
key=np.round(np.concatenate([t1.reshape(-1,1).astype(float),u1.reshape(-1,2)*1e5],1)).astype(np.int64); uk,inv=np.unique(key,axis=0,return_inverse=True); inv=inv.reshape(-1,3)
vi=uk[:,0]; Vp=Q1[vi]; Vn=N1[vi]; Vu=uk[:,1:]/1e5; Vw=W1[vi]
def tang(Vp,Vn,Vu,F):
    e1=Vp[F[:,1]]-Vp[F[:,0]]; e2=Vp[F[:,2]]-Vp[F[:,0]]; d1=Vu[F[:,1]]-Vu[F[:,0]]; d2=Vu[F[:,2]]-Vu[F[:,0]]; r_=1/(d1[:,0]*d2[:,1]-d2[:,0]*d1[:,1]+1e-20)
    tu=(e1*d2[:,1:2]-e2*d1[:,1:2])*r_[:,None]; tv=(e2*d1[:,0:1]-e1*d2[:,0:1])*r_[:,None]; ar=np.linalg.norm(np.cross(e1,e2),axis=1)[:,None]
    a=np.zeros_like(Vp); b_=np.zeros_like(Vp)
    for k in range(3): np.add.at(a,F[:,k],tu/np.linalg.norm(tu,axis=1,keepdims=True)*ar); np.add.at(b_,F[:,k],tv/np.linalg.norm(tv,axis=1,keepdims=True)*ar)
    a-=Vn*(a*Vn).sum(1,keepdims=True); a/=np.linalg.norm(a,axis=1,keepdims=True); w=np.sign((np.cross(Vn,a)*b_).sum(1)); return a,w
Ta,Tw=tang(Vp,Vn,Vu,inv)
i1,b1=raster(np.stack([Vu[inv[:,k]] for k in range(3)],1),S); 
sel=i1[ok]; good=sel>=0; bb=b1[ok]; bw1=np.stack([1-bb.sum(1),bb[:,0],bb[:,1]],1); F1=inv[np.maximum(sel,0)]
lp=lambda f:(f[F1]*bw1[...,None]).sum(1); nz=lambda a:a/np.maximum(np.linalg.norm(a,axis=1,keepdims=True),1e-9)
LN=nz(lp(Vn)); LT=nz(lp(Ta)); LB=nz(np.cross(LN,LT)*np.sign((Tw[F1]*bw1).sum(1))[:,None])
def img(a,fill=0):
    o=np.full((S,S)+a.shape[1:],fill,np.float32); o[ok]=a; return o
_,near_=distance_transform_edt(~ok,return_indices=True); fillin=lambda im: im[near_[0],near_[1]]
hi=fillin(img(h_mm)); Pi=fillin(img(P*1e3))
du=lambda a:(np.roll(a,-1,1)-np.roll(a,1,1))/2; dv=lambda a:-(np.roll(a,-1,0)-np.roll(a,1,0))/2       # v nach oben
hu,hv=du(hi)[ok],dv(hi)[ok]; Pu,Pv=du(Pi)[ok],dv(Pi)[ok]; R1=np.cross(Pv,Nn); R2=np.cross(Nn,Pu); det=(Pu*R1).sum(1)
gr=(hu[:,None]*R1+hv[:,None]*R2)/np.where(abs(det)<1e-9,1e-9,det)[:,None]; gl=np.linalg.norm(gr,axis=1,keepdims=True); gr*=np.minimum(1,1.2/np.maximum(gl,1e-9)); 
inner=distance_transform_edt(ok)[ok]>1.5; gr*=inner[:,None]
Nd=nz(Nn-gr); ts=np.stack([(Nd*LT).sum(1),(Nd*LB).sum(1),(Nd*LN).sum(1)],1); ts[~good]=(0,0,1); ts=nz(ts)
sv=lambda a,f:Image.fromarray((np.clip(fillin(img(a)),0,1)*255+.5).astype(np.uint8)).save(f)
sv(srgb(np.clip(col,0,1)),'farbe.png'); sv(ts*.5+.5,'normal.png')
rough=.60-.07*palm+.10*n2-.06*tipr; rough=rough*(1-nk)+nk*(.27+.05*n3+.12*free); ao=np.clip(1-cc*.45-np.clip(crease,0,1)*.35-edge*.18,0,1)
thin=np.clip(tipr*.7+fw*.35,0,1)
sv(np.stack([ao,rough,thin],1),'orm.png')
np.savez('low.npz',v=Vp,n=Vn,uv=Vu,t=Ta,tw=Tw,w=Vw,f=inv,T=T); print('fertig',time.time()-t0,len(Vp),len(inv))
