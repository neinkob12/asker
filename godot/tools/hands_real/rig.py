"""Gelenke, Gewichte, gestreckte Ruhelage. Raum: Handgelenk 0, Finger -Z, Rücken +Y, Daumen -X (rechte Hand)."""
import numpy as np, scipy.sparse as sp
F=1300/.29
px=lambda x,y:(-(x-500)/F, -.095-(y-650)/F)          # Bild "Rücken" -> x,z
PICK=[[(652,858),(690,1032),(703,1136)],[(553,866),(561,1078),(566,1197)],[(452,862),(439,1042),(434,1160)],[(357,858),(291,1003),(259,1086)],[(655,560),(737,672),(797,826)]]
def load():
    d=np.load('hand_src.npz'); fr=np.load('fr.npz'); R,wr=fr['R'],fr['wr']
    M={}
    for L in(1,2,3): M[L]=((d['v%d'%L]-wr)@R, d['q%d'%L], d['uv%d'%L])
    return M,fr
def mid(P,x,z,k,frac):
    m=(np.hypot(P[:,0]-x,P[:,2]-z)<.0035); y=P[m,1]; return y.max()*(1-frac)+y.min()*frac
def joints(P,fr):
    Cc=[]
    for c in range(5):
        row=[]
        for j,(a,b) in enumerate(PICK[c]):
            x,z=px(a,b); fr_=.42 if c<4 and j==0 else .48
            if c==4 and j==0: fr_=.40
            row.append([x,mid(P,x,z,c,fr_),z])
        t=P[fr['tips'][c]].copy(); b=np.array(row[2]); 
        # Spitze: weitester Punkt entlang des Endglieds, auf der Achse
        s=fr['Ds'][c]; m=(np.abs(s-.010)<.003); ax=P[m].mean(0)-b; ax/=np.linalg.norm(ax); L=((P[s<.02]-b)@ax).max(); row.append(b+ax*L); Cc.append(row)
    return np.array(Cc)
def smooth(x,a,b): t=np.clip((x-a)/(b-a),0,1); return t*t*(3-2*t)
def weights(P,q,J,fing):
    """fing: je Ecke nächste Kette (geodätisch) oder -1"""
    n=len(P); W=np.zeros((n,16)); memb=np.zeros((n,5)); memb[np.arange(n),fing]=1; memb=diffuse(memb,q,260)
    for c in range(5):
        a=J[c]; m=fing==c
        for j in range(3):
            pass
        d=[ (a[j+1]-a[j])/np.linalg.norm(a[j+1]-a[j]) for j in range(3)]
        # Trennebene am Gelenk: Winkelhalbierende
        def side(j):
            if j==0: nrm=d[0] if c<4 else d[0]
            else: nrm=d[j-1]+d[j]; nrm=nrm/np.linalg.norm(nrm)
            return (P-a[j])@nrm
        s0,s1,s2=side(0),side(1),side(2)
        b=[(.012,.012),(.0065,.0065),(.0055,.0055)] if c<4 else [(.018,.016),(.009,.009),(.0065,.0065)]
        k0,k1,k2=[smooth(s,-u,v) for s,(u,v) in zip((s0,s1,s2),b)]
        mm=memb[:,c]
        W[:,1+3*c]=k0*(1-k1)*mm; W[:,2+3*c]=k0*k1*(1-k2)*mm; W[:,3+3*c]=k0*k1*k2*mm
    W[:,0]=1-W[:,1:].sum(1)
    return W
def diffuse(W,q,it):
    n=len(W); E=np.concatenate([q[:,[0,1]],q[:,[1,2]],q[:,[2,3]],q[:,[3,0]]]); A=sp.coo_matrix((np.ones(2*len(E)),(np.r_[E[:,0],E[:,1]],np.r_[E[:,1],E[:,0]])),shape=(n,n)).tocsr(); A.data[:]=1
    D=sp.diags(1/np.asarray(A.sum(1)).ravel()); A=D@A
    for _ in range(it): W=.5*W+.5*(A@W)
    return W/W.sum(1,keepdims=True)
def rot(axis,a):
    axis=axis/np.linalg.norm(axis); K=np.array([[0,-axis[2],axis[1]],[axis[2],0,-axis[0]],[-axis[1],axis[0],0]]); return np.eye(3)+np.sin(a)*K+(1-np.cos(a))*K@K
def swing(a,b):
    a=a/np.linalg.norm(a); b=b/np.linalg.norm(b); v=np.cross(a,b); c=a@b; k=np.array([[0,-v[2],v[1]],[v[2],0,-v[0]],[-v[1],v[0],0]]); return np.eye(3)+k+k@k/(1+c)
def straighten(J):
    """Ziel-Gelenke: Finger gestreckt, leicht gefächert; Daumen bleibt. Gibt Ziel und Drehungen."""
    T=J.copy(); Rr=np.zeros((5,3,3,3))
    yaw=np.radians([5.0,1.0,-3.0,-9.0])
    for c in range(5):
        for j in range(3):
            s=J[c,j+1]-J[c,j]; L=np.linalg.norm(s)
            if c<4: d=np.array([-np.sin(yaw[c]),-.03-.02*j,-np.cos(yaw[c])]); d/=np.linalg.norm(d)
            else: d=s/L
            Rr[c,j]=swing(s,d); T[c,j+1]=T[c,j]+d*L
    return T,Rr
def lbs(P,W,X):
    out=np.zeros_like(P)
    for b in range(W.shape[1]):
        if b in X: r,o,t=X[b]; out+=W[:,b:b+1]*((P-o)@r.T+t)
        else: out+=W[:,b:b+1]*P
    return out
def rest_x(J,T,Rr): return {1+3*c+j:(Rr[c,j],J[c,j],T[c,j]) for c in range(5) for j in range(3)}
def basis(a,b):
    z=(a-b)/np.linalg.norm(a-b); x=np.cross([0,1,0],z); x/=np.linalg.norm(x); return np.stack([x,np.cross(z,x),z],1)
def pose_x(T,flex,spread=(0,0,0,0),thumb=((0,0,0),(0,0,0),0)):
    X={}
    for c in range(5):
        pg=np.eye(3); po=np.zeros(3); G=np.eye(3); base_prev=np.eye(3); org=T[c,0]
        cur=org.copy(); R=np.eye(3)
        for j in range(3):
            B=basis(T[c,j],T[c,j+1])
            if c<4: loc=rot(np.array([0,1,0.]),np.radians(spread[c]) if j==0 else 0)@rot(np.array([1.,0,0]),-np.radians(flex[c][j]))
            else: loc=rot(np.array([0,0,1.]),np.radians(thumb[2]) if j==0 else 0)@rot(np.array([0,1.,0]),np.radians(thumb[1][j]))@rot(np.array([1.,0,0]),-np.radians(thumb[0][j]))
            R=R@B@loc@B.T
            X[1+3*c+j]=(R,T[c,j],cur); cur=cur+R@(T[c,j+1]-T[c,j])
    return X
