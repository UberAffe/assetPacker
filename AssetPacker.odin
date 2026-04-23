package AssetPacker

import "base:runtime"
import "core:c"
import "core:fmt"
import fp "core:path/filepath"
// import "core:image/png"
// import "core:log"
import "core:math"
import "core:os"
import "core:path/slashpath"
import "core:slice"
import "core:strings"
// import "core:time"
// import "core:unicode/utf8"
import rl "vendor:raylib"
import stbim "vendor:stb/image"
import stbrp "vendor:stb/rect_pack"
// import stbtt "vendor:stb/truetype"

ATLAS_SIZE :: 512
default_context: runtime.Context

Atlas :: struct {
	asset:   map[string]Asset,
	texture: rl.Texture2D,
}

Asset :: struct {
	topLeft:    [2]f32, //will always be whole numbers, f32 for compatibility
	dimensions: [2]f32, //will always be whole numbers, f32 for compatibility
}

NameImage :: struct {
	name:  string,
	image: rl.Image,
}

assetToSourceRect :: proc(asset: Asset) -> rl.Rectangle {return{
		asset.topLeft.x,
		asset.topLeft.y,
		asset.dimensions.x - 1,
		asset.dimensions.y - 1,
	}}

assetOffset :: proc(inner: rl.Rectangle, asset: Asset) -> rl.Rectangle {
	return {inner.x + asset.topLeft.x, inner.y + asset.topLeft.y, inner.width, inner.height}
}

packDirectory :: proc(directory: cstring) -> ^Atlas {
	default_context = context
	atlas := new(Atlas)
	images := [dynamic]NameImage{}
	filePaths := rl.LoadDirectoryFiles(directory)
	fmt.printfln("file count: %v", filePaths.count)
	for i in 0 ..< filePaths.count {
		path := filePaths.paths[i]
		sPath := asset_name(fmt.tprint(path))
		im := rl.LoadImage(path)
		atlas.asset[sPath] = {{}, {f32(im.width), f32(im.height)}}
		append(&images, NameImage{sPath, im})
	}

	rc: stbrp.Context
	rc_nodes: [ATLAS_SIZE]stbrp.Node
	stbrp.init_target(&rc, ATLAS_SIZE, ATLAS_SIZE, raw_data(rc_nodes[:]), ATLAS_SIZE)

	pack_rects: [dynamic]stbrp.Rect

	for im, idx in images {
		append(
			&pack_rects,
			stbrp.Rect {
				id = i32(idx),
				w = stbrp.Coord(im.image.width) + 1,
				h = stbrp.Coord(im.image.height) + 1,
			},
		)
	}

	rect_pack_res := stbrp.pack_rects(&rc, raw_data(pack_rects), i32(len(pack_rects)))

	atlas_pixels := make([]rl.Color, ATLAS_SIZE * ATLAS_SIZE)
	atlasImage := rl.Image {
		data    = raw_data(atlas_pixels),
		format  = images[0].image.format,
		width   = ATLAS_SIZE,
		height  = ATLAS_SIZE,
		mipmaps = 1,
	}

	for rp in pack_rects {
		imID := rp.id
		im := images[imID]
		drawImage(&atlasImage, im.image, {i32(rp.x), i32(rp.y)})
		tl := &atlas.asset[im.name]
		tl.topLeft = {f32(rp.x), f32(rp.y)}
		fmt.printfln("texture: %v, offset: %v", im.name, tl.topLeft)
	}

	//convert atlasImage to texture and save it
	// atlas.texture = LoadTextureFromImage(atlasImage)
	crop_size := [2]int{}
	for c, i in atlas_pixels {
		x := i % ATLAS_SIZE
		y := i / ATLAS_SIZE
		if c != {} {
			if x > crop_size.x do crop_size.x = x
			if y > crop_size.y do crop_size.y = y
		}
	}
	crop_size += {1, 1}

	stbim.write_png_to_func(
		imgWrite,
		nil,
		c.int(crop_size.x),
		c.int(crop_size.y),
		4,
		raw_data(atlas_pixels),
		ATLAS_SIZE * size_of(rl.Color),
	)

	atlas.texture = rl.LoadTexture("atlas.png")

	for im in images {
		rl.UnloadImage(im.image)
	}
	return atlas
}

imgWrite :: proc "c" (ctx, data: rawptr, size: c.int) {
	context = default_context
	successful:=os.write_entire_file("atlas.png", slice.bytes_from_ptr(data, int(size)))
}

drawImage :: proc(to: ^rl.Image, from: rl.Image, offset: [2]i32) {
	toColors := cast([^]rl.Color)(to.data)
	fromColors := cast([^]rl.Color)(from.data)
	for x in 0 ..< i32(from.width) {
		for y in 0 ..< i32(from.height) {
			toPos := (x + offset.x) + (y + offset.y) * i32(to.width)
			fromPos := x + y * i32(from.width)
			toColors[toPos] = fromColors[fromPos]
		}
	}
}

// Returns the format I want for names in atlas.odin. Takes the name from a path
// and turns it from player_jump.png to Player_Jump.
asset_name :: proc(path: string) -> string {
	return fmt.tprintf(
		"%s",
		strings.to_ada_case(slashpath.name(slashpath.base(fp.short_stem(path)))),
	)
}
