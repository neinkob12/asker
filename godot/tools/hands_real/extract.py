"""Rechte Hand mit Unterarm aus dem CC0-Körper von Blender Studio, Stufen 1..3 -> npz"""
import bpy,numpy as np
import sys
f=sys.argv[1]
with bpy.data.libraries.load(f) as (a,b): b.objects=['GEO-body_male_realistic']
o=b.objects[0]; bpy.context.scene.collection.objects.link(o); o.location=(0,0,0)
for m in o.modifiers: print(m.type,m.total_levels)
out={}
for L in (0,1,2,3):
    o.modifiers[0].levels=L; bpy.context.view_layer.update()
    e=o.evaluated_get(bpy.context.evaluated_depsgraph_get()); me=e.to_mesh()
    v=np.empty(len(me.vertices)*3); me.vertices.foreach_get('co',v); v=v.reshape(-1,3)
    n=np.empty(len(me.vertices)*3); me.vertices.foreach_get('normal',n); n=n.reshape(-1,3)
    q=np.empty(len(me.loops),int); me.loops.foreach_get('vertex_index',q)
    s=np.empty(len(me.polygons),int); me.polygons.foreach_get('loop_total',s)
    uv=np.empty(len(me.loops)*2); me.uv_layers[0].data.foreach_get('uv',uv); uv=uv.reshape(-1,2)
    print(L,len(v),set(s.tolist()))
    if L==0:
        import collections
        continue
    q=q.reshape(-1,4); uv=uv.reshape(-1,4,2)
    # rechte Seite, Arm: ab Ellbogen
    c=v[q].mean(1); sel=(c[:,0]<-.27)&(c[:,2]<1.12)
    # zusammenhängend mit Fingerspitze
    q=q[sel]; uv=uv[sel]
    import scipy.sparse as sp, scipy.sparse.csgraph as cg
    E=np.concatenate([q[:,[0,1]],q[:,[1,2]],q[:,[2,3]],q[:,[3,0]]]); g=sp.coo_matrix((np.ones(len(E)),(E[:,0],E[:,1])),shape=(len(v),)*2)
    k,lab=cg.connected_components(g,False); tip=np.argmin(v[:,0]); keep=lab[q[:,0]]==lab[tip]
    q=q[keep]; uv=uv[keep]; u,inv=np.unique(q,return_inverse=True)
    out['v%d'%L]=v[u]; out['n%d'%L]=n[u]; out['q%d'%L]=inv.reshape(-1,4); out['uv%d'%L]=uv
    print('  hand',len(u),len(q),v[u].min(0),v[u].max(0),'uv',uv.reshape(-1,2).min(0),uv.reshape(-1,2).max(0))
np.savez('hand_src.npz',**out)
