"""Gelenke, Gewichte und gestreckte Ruhehaltung."""
import numpy as np, rig
M,fr=rig.load(); P,q,uv=M[3]; J=rig.joints(P,fr)
for c in range(5): print(c,np.round(J[c]*1000).tolist(),[round(1000*np.linalg.norm(J[c,j+1]-J[c,j])) for j in range(3)], round(1000*np.linalg.norm(J[c,0]-[0,0,-.06])))
near=np.argmin(fr['Ds'],0)
W=rig.weights(P,q,J,near); W=rig.diffuse(W,q,40)
T,Rr=rig.straighten(J); Q=rig.lbs(P,W,rig.rest_x(J,T,Rr))
np.savez('rest.npz',Q=Q,T=T,W=W,q=q)
