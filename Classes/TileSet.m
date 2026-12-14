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

// NetHack 5.0: glyph2tile[] was replaced by glyph_map glyphmap[MAX_GLYPH]
// (defined in the generated src/tile.c); the tile index is glyphmap[g].tileidx.
extern glyph_map glyphmap[];

static TileSet *instance = nil;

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
			numImages = x*y;
			images = malloc(numImages * sizeof(CGImageRef));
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
	return images[i];
}

- (CGImageRef) imageForGlyph:(int)g atX:(int)x y:(int)y {
	return [self imageAt:[TileSet glyphToTileIndex:g]];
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
