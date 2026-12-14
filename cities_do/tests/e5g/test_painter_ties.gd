extends "res://tests/e5g/test_painter_permutation.gd"
## Native, 640x480. Compare both draws with the ordinary in-tree move path.
## Distinct ID colors and overlapping sprites make equal-Y ties observable.
func run():
 var reference:Array=await frames(true)
 var actual:Array=await frames(false)
 check(reference.size()==12 and actual.size()==12,"draw count")
 for i in range(12):
  check(reference[i]==actual[i],"permutation %d draw %d"%[i>>1,i%2])
  if i>=3 and i%2==1:check(reference[i]!=reference[i-2],"order-sensitive reference")
 check(escaped==0,"observed nodes remain attached")
 print("PAINTER_TIES checks=%d failures=%d"%[checks,failures]);quit(int(failures!=0))

func frames(observed:bool)->Array:
 view=View.new();view.city=View.Model.new(200,200,42)
 view.origin=Vector2.ZERO;view.map_zoom=1.0
 for i in N:view.city.buildings.append(row(i))
 root.add_child(view);renderer=view.world_renderer
 renderer.set_process(false)
 original=renderer.buildings.duplicate()
 var patch:=Image.create(9,9,false,Image.FORMAT_RGBA8)
 patch.fill(Color.WHITE)
 var tex:=ImageTexture.create_from_image(patch)
 for i in 3:
  var extra:=Sprite2D.new()
  extra.texture=tex;extra.modulate=Color.MAGENTA;extra.position=Vector2(153+i*60,102)
  renderer.actors.add_child(extra);extra.tree_exiting.connect(on_exit)
 suffix=renderer.actors.get_children().slice(N)
 if observed:original[1].tree_exiting.connect(on_exit)
 var rows:Array=view.city.buildings.duplicate()
 var result:Array=[]
 for k in 6:
  if k>0:
   var next:Array=[]
   for j in N:
    var even_index:=(j%2048)*2
    var group:=floori(j/2048.0)
    var rank:int=[j,N-1-j,even_index+group,even_index+1-group,N-1-j,j][k]
    next.append(rows[rank])
   # A small ordinary edit can be followed by a large reorder before
   # its draw, even after multiple frames in the underground view.
   if k>=4:
    if k==5:view.transit_view.underground=true;view.transit_view.sync_visibility()
    var lots:Array=view.city.buildings
    var neighbor:=2048 if k==4 else 1
    var saved:Dictionary=lots[0]
    lots[0]=lots[neighbor];lots[neighbor]=saved
    renderer.synchronize()
    if k==5:
     for hidden_frame in 2:
      await process_frame
      await RenderingServer.frame_post_draw
     view.transit_view.underground=false;view.transit_view.sync_visibility()
   view.city.buildings.assign(next);renderer.synchronize()
   if k==1 and renderer.has_method("_batch_painter_order"):
    var batched:bool=renderer._last_batch_draw==Engine.get_frames_drawn()
    check(batched!=observed,"large reversal dispatch")
  verify_order(str(k))
  for i in N:
   var node:Sprite2D=original[i+1]
   node.texture=tex;node.offset=Vector2.ZERO;node.scale=Vector2.ONE;node.visible=true
   node.position=Vector2(128+(i%64)*6,42+floori(i/64.0)*6)
   node.self_modulate=Color8(32+(i%64)*3,32+floori(i/64.0)*3,32+(i*37)%191)
  for draw_index in 2:
   await process_frame
   await RenderingServer.frame_post_draw
   var image:=root.get_texture().get_image()
   check(image.get_size()==Vector2i(640,480) and image.get_format()==Image.FORMAT_RGBA8,"framebuffer")
   result.append(image.get_data())
 if observed:original[1].tree_exiting.disconnect(on_exit)
 for node in suffix:
  if node.tree_exiting.is_connected(on_exit):node.tree_exiting.disconnect(on_exit)
 view.free()
 return result

func on_exit():escaped+=1
