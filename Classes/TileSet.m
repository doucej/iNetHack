//
//  TileSet.m
//  iNetHack
//
//  Created by dirk on 7/12/09.
//  Copyright 2009 Dirk Zimmermann. All rights reserved.
//

//  This file is part of iNetHack.
//
//  iNetHack is free software: you can redistribute it and/or modify
//  it under the terms of the GNU General Public License as published by
//  the Free Software Foundation, version 2 of the License only.
//
//  iNetHack is distributed in the hope that it will be useful,
//  but WITHOUT ANY WARRANTY; without even the implied warranty of
//  MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
//  GNU General Public License for more details.
//
//  You should have received a copy of the GNU General Public License
//  along with iNetHack.  If not, see <http://www.gnu.org/licenses/>.

#import "TileSet.h"
#include "hack.h"
#include "TileRemap.h"

// NetHack 5.0: glyph2tile[] was replaced by glyph_map glyphmap[MAX_GLYPH]
// (defined in the generated src/tile.c); the tile index is glyphmap[g].tileidx.
// The bundled tileset sheets are still laid out per 3.6.7 (1082 tiles), so we
// translate 5.0 tileidx -> legacy sheet slot via the generated TileRemap.h
// (see tools/generate_tile_remap.py). -1 entries render as a blank tile.
extern glyph_map glyphmap[];

static TileSet *instance = nil;

// Lazily-created fully transparent tile, used for NetHack 5.0 tiles that have
// no counterpart in the legacy sheet (tile_remap[] == -1).
static CGImageRef blankTileImage(CGFloat w, CGFloat h) {
    static CGImageRef blank = NULL;
    if (!blank) {
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGContextRef ctx = CGBitmapContextCreate(NULL, w, h, 8, 0, cs,
                                                 kCGImageAlphaPremultipliedFirst);
        blank = CGBitmapContextCreateImage(ctx);
        CGContextRelease(ctx);
        CGColorSpaceRelease(cs);
    }
    return blank;
}

@implementation TileSet

+ (TileSet *) instance {
        return instance;
}

+ (int) glyphToTileIndex:(int)g {
        return glyphmap[g].tileidx;
}

- (id) initWithImage:(UIImage *)image tileSize:(CGSize)ts {
	if (self = [super init]) {
		tileSize = ts;
		if (image) {
			CGImageRef base = image.CGImage;
			int x = CGImageGetWidth(base) / tileSize.width;
			int y = CGImageGetHeight(base) / tileSize.height;
			numImages = x*y;			// Sheets laid out per the full NetHack 5.0 tile table (2303 tiles,
			// e.g. Nevanda 5.0) use tileidx directly; legacy 3.6.7-era sheets
			// (1480 slots) need the TileRemap.h translation.
			native50Sheet = (numImages >= TILE_REMAP_SIZE);			images = malloc(numImages * sizeof(CGImageRef));
			int index = 0;
			for (int j = 0; j < y; ++j) {
				for (int i = 0; i < x; ++i) {
					CGRect r = CGRectMake(i*tileSize.width, j*tileSize.height, tileSize.width, tileSize.height);
					images[index++] = CGImageRetain(CGImageCreateWithImageInRect(base, r));
				}
			}
		}
		if (!instance) {
			instance = self;
		}
	}
	return self;
}

- (CGImageRef) imageAt:(int)i {
	if (i < 0 || i >= numImages) {
		return blankTileImage(tileSize.width, tileSize.height);
	}
	return images[i];
}

// Translate a NetHack 5.0 tile index to a slot in the tileset sheet.
// Native 5.0 sheets use the index directly; legacy sheets go through the
// remap table, which returns -1 when the sheet has no equivalent art.
- (int) sheetIndexForTile:(int)tile {
	if (native50Sheet) {
		return tile;
	}
	if (tile < 0 || tile >= TILE_REMAP_SIZE) {
		return -1;
	}
	return tile_remap[tile];
}

- (CGImageRef) imageForGlyph:(int)g atX:(int)x y:(int)y {
	return [self imageAt:[self sheetIndexForTile:[TileSet glyphToTileIndex:g]]];
}

- (CGImageRef) imageForGlyph:(int)g {
	return [self imageForGlyph:g atX:0 y:0];
}

- (void) dealloc {
	for (int i = 0; i < numImages; ++i) {
		CGImageRelease(images[i]);
	}
	free(images);
	[super dealloc];
}

@end
