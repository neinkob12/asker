"""Achsen der Hand (Handgelenk, Finger, Handrücken) und Wege über die Haut zu den fünf Kuppen."""
import numpy as np, scipy.sparse as sp, scipy.sparse.csgraph as cg
d=np.load('hand_src.npz'); v,q,n=d['v3'],d['q3'],d['n3']
E=np.concatenate([q[:,[0,1]],q[:,[1,2]],q[:,[2,3]],q[:,[3,0]]]); L=np.linalg.norm(v[E[:,0]]-v[E[:,1]],axis=1)
g=sp.coo_matrix((L,(E[:,0],E[:,1])),shape=(len(v),)*2).tocsr()
near=lambda p:int(np.argmin(np.linalg.norm(v-np.array(p),axis=1)))
tips=[near(p) for p in((-.42,-.162,.741),(-.434,-.139,.718),(-.429,-.109,.712),(-.428,-.06,.725))]+[int(np.argmin(v[:,1]))]
Ds=np.array([cg.dijkstra(g,False,t) for t in tips])
def cen(k,s): m=np.abs(Ds[k]-s)<.0025; m&=np.argmin(Ds,0)==k; return v[m].mean(0)
C=[np.array([cen(k,s) for s in np.arange(.004,.10,.002)]) for k in range(5)]
wr=v[(v[:,2]<.93)&(v[:,2]>.92)].mean(0); print('wr',wr)
mc=[C[k][40] for k in range(4)]
z=wr-(mc[1]+mc[2])/2; z/=np.linalg.norm(z); x=mc[3]-mc[0]; y=np.cross(z,x); y/=np.linalg.norm(y); x=np.cross(y,z)
R=np.stack([x,y,z],1); print('det',np.linalg.det(R)); 
P=(v-wr)@R; Cn=[(c-wr)@R for c in C]
np.savez('fr.npz',R=R,wr=wr,tips=tips,Ds=Ds,P=P,C=np.array(Cn))
