package vision.formats._internal.zip.brotli.decode;
import vision.formats._internal.zip.brotli.decode.BitReader;
import vision.formats._internal.zip.brotli.decode.Context;
import vision.formats._internal.zip.brotli.decode.huffman.HuffmanCode;
import vision.formats._internal.zip.brotli.decode.huffman.HuffmanTreeGroup;
import vision.formats._internal.zip.brotli.DefaultFunctions;
import haxe.ds.Vector;
import haxe.io.Bytes;
import vision.formats._internal.zip.brotli.decode.streams.BrotliOutput;
import vision.formats._internal.zip.brotli.decode.state.BrotliState;
import vision.formats._internal.zip.brotli.decode.State.BrotliStateInit;
import vision.formats._internal.zip.brotli.decode.bit_reader.BrotliBitReader;
import vision.formats._internal.zip.brotli.decode.BitReader.*;
import vision.formats._internal.zip.brotli.FunctionMalloc.*;
import vision.formats._internal.zip.brotli.decode.huffman.*;
import vision.formats._internal.zip.brotli.decode.Huffman.*;
import vision.formats._internal.zip.brotli.DefaultFunctions.*;
import vision.formats._internal.zip.brotli.decode.Dictionary.*;
import vision.formats._internal.zip.brotli.decode.Streams.*;
import vision.formats._internal.zip.brotli.decode.Port.*;
import vision.formats._internal.zip.brotli.decode.Prefix.*;
import vision.formats._internal.zip.brotli.decode.Context.*;
import vision.formats._internal.zip.brotli.decode.Transforms.*;


/** Outcome of a decode step, including whether it can resume with more input or output space. **/
enum
abstract BrotliResult(Int) {
	/* Decoding error, e.g. corrupt input or no memory */
	var BROTLI_RESULT_ERROR = 0;
	/* Successfully completely done */
	var BROTLI_RESULT_SUCCESS = 1;
	/* Partially done, but must be called again with more input */
	var BROTLI_RESULT_NEEDS_MORE_INPUT = 2;
	/* Partially done, but must be called again with more output */
	var BROTLI_RESULT_NEEDS_MORE_OUTPUT = 3;
}
/**
	Decodes a Brotli byte stream into a bounded output. Each compressed
	meta-block describes coding tables for literals, insert-and-copy commands,
	and distances. Literals append bytes. Copy commands reuse earlier output
	from a sliding history window or expand a word from the static dictionary.
	Context maps select different tables based on nearby bytes or command lengths.
	Uncompressed blocks bypass entropy decoding.
**/
class Decode
{
	/**
		Returns the status for a malformed or unsupported stream.
	**/
	static inline function BROTLI_FAILURE() {
		return BROTLI_RESULT_ERROR;
	}
	//46
	/**
		Disabled tracing hook for an unsigned value.
	**/
	static inline function BROTLI_LOG_UINT(x) {
	}
	/**
		Disabled tracing hook for an indexed array value.
	**/
	static inline function BROTLI_LOG_ARRAY_INDEX(array_name, idx) {

	}
	//48
	/**
		Disabled tracing hook for a decoder message.
	**/
	static inline function BROTLI_LOG(x) {
	}
	/**
		Disabled tracing hook for a byte vector.
	**/
	static inline function BROTLI_LOG_UCHAR_VECTOR(v, len) {

	}
static public inline var kDefaultCodeLength = 8;
static public inline var kCodeLengthRepeatCode = 16;
static public inline var kNumLiteralCodes = 256;
static public inline var kNumInsertAndCopyCodes = 704;
static public inline var kNumBlockLengthCodes = 26;
static public inline var kLiteralContextBits = 6;
static public inline var kDistanceContextBits = 2;
static public inline var HUFFMAN_TABLE_BITS = 8;
static public inline var HUFFMAN_TABLE_MASK = 0xff;
//64
static public inline var CODE_LENGTH_CODES = 18;
static var kCodeLengthCodeOrder = [//const uint8_t [CODE_LENGTH_CODES]
  1, 2, 3, 4, 0, 5, 17, 6, 16, 7, 8, 9, 10, 11, 12, 13, 14, 15
];
static public inline var NUM_DISTANCE_SHORT_CODES = 16;
static var kDistanceShortCodeIndexOffset:Array<Int> = [//[NUM_DISTANCE_SHORT_CODES]
  3, 2, 1, 0, 3, 3, 3, 3, 3, 3, 2, 2, 2, 2, 2, 2
];

static var kDistanceShortCodeValueOffset:Array<Int> = [//[NUM_DISTANCE_SHORT_CODES]
  0, 0, 0, 0, -1, 1, -2, 2, -3, 3, -1, 1, -2, 2, -3, 3
];

	//77
/**
	Reads the prefix code selecting the base-two logarithm of the history window size.
**/
static function DecodeWindowBits(bitReader:BrotliBitReader):Int {
  var extraWindowBits:Int;
  if (BrotliReadBits(bitReader, 1) == 0) {
    return 16;
  }
  extraWindowBits = BrotliReadBits(bitReader, 3);
  if (extraWindowBits > 0) {
    return 17 + extraWindowBits;
  }
  extraWindowBits = BrotliReadBits(bitReader, 3);
  if (extraWindowBits > 0) {
    return 8 + extraWindowBits;
  }
  return 17;
}
//93
/* Decodes a number in the range [0..255], by reading 1 - 11 bits. */
/**
	Reads a compact value from zero to 255 by decoding its bit count and low-order payload.
**/
static function DecodeVarLenUint8(bitReader:BrotliBitReader):Int {
  if (BrotliReadBits(bitReader, 1)==1) {
    var nbits:Int = BrotliReadBits(bitReader, 3);
    if (nbits == 0) {
      return 1;
    } else {
      return BrotliReadBits(bitReader, nbits) + (1 << nbits);
    }
  }
  return 0;
}

//106
/* Advances the bit reader position to the next byte boundary and verifies
   that any skipped bits are set to zero. */
/**
	Consumes the bits through the next byte boundary and checks that padding is zero.
**/
static function JumpToByteBoundary(bitReader:BrotliBitReader):Bool {
  var new_bit_pos:UInt = (bitReader.bit_pos_ + 7) & ~7;// (uint32_t)(~7UL);
  var pad_bits:UInt = BrotliReadBits(bitReader, (new_bit_pos - bitReader.bit_pos_));
  return pad_bits == 0;
}
//114
/**
	Decodes the block length and final, metadata and uncompressed flags into the supplied output slots.
**/
static function DecodeMetaBlockLength(bitReader:BrotliBitReader,
                                 meta_block_length:Array<Int>,//int*
                                 input_end:Array<Int>,//int*
                                 is_metadata:Array<Int>,//int*
                                 is_uncompressed:Array<Int>//int*
								 ):Bool {
  var size_nibbles:Int;
  var size_bytes:Int;
  var i:Int;
  input_end[0] = BrotliReadBits(bitReader, 1);
  meta_block_length[0] = 0;
  is_uncompressed[0] = 0;
  is_metadata[0] = 0;
  if (input_end[0]==1 && BrotliReadBits(bitReader, 1)==1) {
    return true;
  }
  size_nibbles = BrotliReadBits(bitReader, 2) + 4;
  if (size_nibbles == 7) {
    is_metadata[0] = 1;
    /* Verify reserved bit. */
    if (BrotliReadBits(bitReader, 1) != 0) {
      return false;
    }
    size_bytes = BrotliReadBits(bitReader, 2);
    if (size_bytes == 0) {
      return true;
    }
    for (i in 0...size_bytes) {
      var next_byte:Int = BrotliReadBits(bitReader, 8);
      if (i + 1 == size_bytes && size_bytes > 1 && next_byte == 0) {
        return false;
      }
      meta_block_length[0] |= next_byte << (i * 8);
    }
  } else {
    for (i in 0...size_nibbles) {
      var next_nibble:Int = BrotliReadBits(bitReader, 4);
      if (i + 1 == size_nibbles && size_nibbles > 4 && next_nibble == 0) {
        return false;
      }
      meta_block_length[0] |= next_nibble << (i * 4);
    }
  }
  ++meta_block_length[0];
  if (!(input_end[0]==1) && !(is_metadata[0]==1)) {
    is_uncompressed[0] = BrotliReadBits(bitReader, 1);
  }
  return true;
}

//163
/* Decodes the next Huffman code from bit-stream. */
/**
	Uses a first-level prefix table and, for longer codes, a second-level table to decode one symbol.
**/
static function ReadSymbol(table:Vector<HuffmanCode>,
                                    table_off:Int,
                                    bitReader:BrotliBitReader):Int {
  var nbits:Int;
  BrotliFillBitWindow(bitReader);
  table_off += (bitReader.val_ >> bitReader.bit_pos_) & HUFFMAN_TABLE_MASK;
  if (PREDICT_FALSE(table[table_off].bits > HUFFMAN_TABLE_BITS)) {
    bitReader.bit_pos_ += HUFFMAN_TABLE_BITS;
    nbits = table[table_off].bits - HUFFMAN_TABLE_BITS;
    table_off += table[table_off].value;
    table_off += (bitReader.val_ >> bitReader.bit_pos_) & ((1 << nbits) - 1);
  }
  bitReader.bit_pos_ += table[table_off].bits;
  return table[table_off].value;
}

//195
/**
	Decodes the main alphabet’decoderState code lengths through a smaller prefix tree, expanding repeated lengths.
**/
static function ReadHuffmanCodeLengths(
    code_length_code_lengths:Vector<UInt>,//const uint8_t*
    num_symbols:Int, code_lengths:Vector<UInt>,//uint8_t*
    decoderState:BrotliState) {
  var bitReader:BrotliBitReader = decoderState.bitReader;
  //switch (decoderState.sub_state[1]) {
    if(decoderState.sub_state[1]== BROTLI_STATE_SUB_HUFFMAN_LENGTH_BEGIN) {
      decoderState.symbol = 0;
      decoderState.prev_code_len = kDefaultCodeLength;
      decoderState.repeat = 0;
      decoderState.repeat_code_len = 0;
      decoderState.space = 32768;

      if (!(BrotliBuildHuffmanTable(decoderState.table, 0, 5,
                                   code_length_code_lengths,
                                   CODE_LENGTH_CODES)>1)) {
        BROTLI_LOG((
            "[ReadHuffmanCodeLengths] Building code length tree failed: "));
        BROTLI_LOG_UCHAR_VECTOR(code_length_code_lengths, CODE_LENGTH_CODES);
        return BROTLI_FAILURE();
      }
      decoderState.sub_state[1] = BROTLI_STATE_SUB_HUFFMAN_LENGTH_SYMBOLS;
	}
      /* No break, continue to next state. */
    if(decoderState.sub_state[1]== BROTLI_STATE_SUB_HUFFMAN_LENGTH_SYMBOLS) {
      while (decoderState.symbol < num_symbols && decoderState.space > 0) {
        var lengthTable:Vector<HuffmanCode> = decoderState.table;//const
        var tableIndex:Int = 0;//const
        var code_len:UInt;
        if (!BrotliReadMoreInput(bitReader)) {
          return BROTLI_RESULT_NEEDS_MORE_INPUT;
        }
        BrotliFillBitWindow(bitReader);
        tableIndex += (bitReader.val_ >> bitReader.bit_pos_) & 31;
        bitReader.bit_pos_ += lengthTable[tableIndex].bits;
        code_len = lengthTable[tableIndex].value;
        /* We predict that branch will be taken and write value now.
           Even if branch is mispredicted - it works as prefetch. */
        code_lengths[decoderState.symbol] = code_len;
        if (code_len < kCodeLengthRepeatCode) {
          decoderState.repeat = 0;
          if (code_len != 0) {
            decoderState.prev_code_len = code_len;
            decoderState.space -= 32768 >> code_len;
          }
          decoderState.symbol++;
        } else {
          var extra_bits:Int = code_len - 14;//const
          var old_repeat:Int;
          var repeat_delta:Int;
          var new_len:UInt = 0;
          if (code_len == kCodeLengthRepeatCode) {
            new_len =  decoderState.prev_code_len;
          }
          if (decoderState.repeat_code_len != new_len) {
            decoderState.repeat = 0;
            decoderState.repeat_code_len = new_len;
          }
          old_repeat = decoderState.repeat;
          if (decoderState.repeat > 0) {
            decoderState.repeat -= 2;
            decoderState.repeat <<= extra_bits;
          }
          decoderState.repeat += BrotliReadBits(bitReader, extra_bits) + 3;
          repeat_delta = decoderState.repeat - old_repeat;
          if (decoderState.symbol + repeat_delta > num_symbols) {
            return BROTLI_FAILURE();
          }
		  //	&
          memset(code_lengths,(decoderState.symbol), decoderState.repeat_code_len,
                 repeat_delta);
          decoderState.symbol += repeat_delta;
          if (decoderState.repeat_code_len != 0) {
            decoderState.space -= repeat_delta << (15 - decoderState.repeat_code_len);
          }
        }
      }
      if (decoderState.space != 0) {
        BROTLI_LOG(("[ReadHuffmanCodeLengths] decoderState.space = "+decoderState.space+"\n"));
        return BROTLI_FAILURE();
      }
	  //	&
      memset(code_lengths,(decoderState.symbol), 0, (num_symbols - decoderState.symbol));
      decoderState.sub_state[1] = BROTLI_STATE_SUB_NONE;
      return BROTLI_RESULT_SUCCESS;
	}
    //default:
    //  return BROTLI_FAILURE();
  //}
  return BROTLI_FAILURE();
}

//282
/**
	Reads a simple or complex Brotli prefix code and constructs its decode table.
**/
static public function ReadHuffmanCode(alphabet_size:Int,
                                    table:Vector<HuffmanCode>,
									table_off:Int,
                                    opt_table_size,//:Array<Int>//int*
                                    decoderState:BrotliState) {
  var bitReader:BrotliBitReader = decoderState.bitReader;
  var result:BrotliResult = BROTLI_RESULT_SUCCESS;
  var table_size:Int = 0;
  /* State machine */
  while (true) {
    //switch(decoderState.sub_state[1]) {
      if(decoderState.sub_state[1]== BROTLI_STATE_SUB_NONE){
        if (!BrotliReadMoreInput(bitReader)) {
          return BROTLI_RESULT_NEEDS_MORE_INPUT;
        }
        /*TODO:decoderState.code_lengths =
            (uint8_t*)BrotliSafeMalloc((uint64_t)alphabet_size,
                                       sizeof( * decoderState.code_lengths));*/
		decoderState.code_lengths = new Vector<UInt>(alphabet_size);
        if (decoderState.code_lengths == null) {
          return BROTLI_FAILURE();
        }
        /* simple_code_or_skip is used as follows:
           1 for simple code;
           0 for no skipping, 2 skips 2 code lengths, 3 skips 3 code lengths */
        decoderState.simple_code_or_skip = BrotliReadBits(bitReader, 2);
        BROTLI_LOG_UINT(decoderState.simple_code_or_skip);
        if (decoderState.simple_code_or_skip == 1) {
          /* Read symbols, codes & code lengths directly. */
          var i:Int;
          var max_bits_counter:Int = alphabet_size - 1;
          var max_bits:Int = 0;
          var symbols = [ 0,0,0,0 ];//[4]
          var num_symbols = BrotliReadBits(bitReader, 2) + 1;//const
          while (max_bits_counter>0) {
            max_bits_counter >>= 1;
            ++max_bits;
          }
          memset(decoderState.code_lengths, 0, 0, alphabet_size);
          for (i in 0...num_symbols) {
            symbols[i] = BrotliReadBits(bitReader, max_bits);
            if (symbols[i] >= alphabet_size) {
              return BROTLI_FAILURE();
            }
            decoderState.code_lengths[symbols[i]] = 2;
          }
          decoderState.code_lengths[symbols[0]] = 1;
          switch (num_symbols) {
            case 1:
            case 3:
              if ((symbols[0] == symbols[1]) ||
                  (symbols[0] == symbols[2]) ||
                  (symbols[1] == symbols[2])) {
                return BROTLI_FAILURE();
              }
            case 2:
              if (symbols[0] == symbols[1]) {
                return BROTLI_FAILURE();
              }
              decoderState.code_lengths[symbols[1]] = 1;
            case 4:
              if ((symbols[0] == symbols[1]) ||
                  (symbols[0] == symbols[2]) ||
                  (symbols[0] == symbols[3]) ||
                  (symbols[1] == symbols[2]) ||
                  (symbols[1] == symbols[3]) ||
                  (symbols[2] == symbols[3])) {
                return BROTLI_FAILURE();
              }
              if (BrotliReadBits(bitReader, 1)==1) {
                decoderState.code_lengths[symbols[2]] = 3;
                decoderState.code_lengths[symbols[3]] = 3;
              } else {
                decoderState.code_lengths[symbols[0]] = 2;
              }
          }
          BROTLI_LOG_UINT(num_symbols);
          decoderState.sub_state[1] = BROTLI_STATE_SUB_HUFFMAN_DONE;
          continue;
        } else {  /* Decode Huffman-coded code lengths. */
          var i:Int;
          var space:Int = 32;
          var num_codes:Int = 0;
          /* Static Huffman code for the code length code lengths */
          var huff:Array<HuffmanCode> = [// [16]
            new HuffmanCode(2, 0), new HuffmanCode(2, 4), new HuffmanCode(2, 3), new HuffmanCode(3, 2), new HuffmanCode(2, 0), new HuffmanCode(2, 4), new HuffmanCode(2, 3), new HuffmanCode(4, 1),
            new HuffmanCode(2, 0), new HuffmanCode(2, 4), new HuffmanCode(2, 3), new HuffmanCode(3, 2), new HuffmanCode(2, 0), new HuffmanCode(2, 4), new HuffmanCode(2, 3), new HuffmanCode(4, 5)
          ];
          for (i in 0...CODE_LENGTH_CODES) {
            decoderState.code_length_code_lengths[i] = 0;
          }
          for (i in decoderState.simple_code_or_skip...CODE_LENGTH_CODES) {
			  if (!(space > 0)) break;//FIX
            var code_len_idx:Int = kCodeLengthCodeOrder[i];//const
            var lengthTable = huff;//const
            var tableIndex:Int = 0;
            var codeLength:UInt;
            BrotliFillBitWindow(bitReader);
            tableIndex += (bitReader.val_ >> bitReader.bit_pos_) & 15;
            bitReader.bit_pos_ += lengthTable[tableIndex].bits;
            codeLength = lengthTable[tableIndex].value;
            decoderState.code_length_code_lengths[code_len_idx] = codeLength;
            BROTLI_LOG_ARRAY_INDEX(decoderState.code_length_code_lengths, code_len_idx);
            if (codeLength != 0) {
              space -= (32 >> codeLength);
              ++num_codes;
            }
          }
          if (!(num_codes == 1 || space == 0)) {
            return BROTLI_FAILURE();
          }
          decoderState.sub_state[1] = BROTLI_STATE_SUB_HUFFMAN_LENGTH_BEGIN;
        }
	  }
        /* No break, go to next state */
      if(decoderState.sub_state[1]== BROTLI_STATE_SUB_HUFFMAN_LENGTH_BEGIN || decoderState.sub_state[1]==BROTLI_STATE_SUB_HUFFMAN_LENGTH_SYMBOLS){
        result = ReadHuffmanCodeLengths(decoderState.code_length_code_lengths,
                                        alphabet_size, decoderState.code_lengths, decoderState);
        if (result != BROTLI_RESULT_SUCCESS) return result;
        decoderState.sub_state[1] = BROTLI_STATE_SUB_HUFFMAN_DONE;
	  }
        /* No break, go to next state */
      if(decoderState.sub_state[1]== BROTLI_STATE_SUB_HUFFMAN_DONE){
        table_size = BrotliBuildHuffmanTable(table, table_off, HUFFMAN_TABLE_BITS,
                                             decoderState.code_lengths, alphabet_size);
        if (table_size == 0) {
          BROTLI_LOG(("[ReadHuffmanCode] BuildHuffmanTable failed: "));
          BROTLI_LOG_UCHAR_VECTOR(decoderState.code_lengths, alphabet_size);
          return BROTLI_FAILURE();
        }
        //TODO:free(decoderState.code_lengths);
        decoderState.code_lengths = null;
        if (opt_table_size!=null) {//TODO:
          opt_table_size[0] = table_size;
        }
        decoderState.sub_state[1] = BROTLI_STATE_SUB_NONE;
        return result;
	  }
      //default:
      //  return BROTLI_FAILURE();  /* unknown state */
    //}
  }

  return BROTLI_FAILURE();
}

//427
/**
	Reads a block-length symbol and adds its extra bits to the symbol’decoderState base length.
**/
static function ReadBlockLength(table:Vector<HuffmanCode>,
                                         table_off:Int,
                                         bitReader:BrotliBitReader):Int {
  var code:Int;
  var nbits:Int;
  code = ReadSymbol(table, table_off, bitReader);
  nbits = kBlockLengthPrefixCode[code].nbits;
  return kBlockLengthPrefixCode[code].offset + BrotliReadBits(bitReader, nbits);
}

//435
/**
	Resolves a short distance code relative to recent copy distances.
**/
static function TranslateShortCodes(code:Int, ringbuffer:Vector<Int>, index:Int):Int {
  var distance:Int;
  if (code < NUM_DISTANCE_SHORT_CODES) {
    index += kDistanceShortCodeIndexOffset[code];
    index &= 3;
    distance = ringbuffer[index] + kDistanceShortCodeValueOffset[code];
  } else {
    distance = code - NUM_DISTANCE_SHORT_CODES + 1;
  }
  return distance;
}

//448
/**
	Restores context-map symbols by selecting each encoded index from a list and moving that symbol to the front.
**/
static function InverseMoveToFrontTransform(contextMap:Vector<UInt>, symbolCount:Int) {//uint8_t*
  var rankedSymbols:Vector<UInt>=new Vector<UInt>(256);
  var i:Int;
  for (i in 0...256) {
    rankedSymbols[i] = i;
  }
  for (i in 0...symbolCount) {
    var index:UInt = contextMap[i];
    var value:UInt = rankedSymbols[index];
    contextMap[i] = value;
    while (index>0) {//TODO:WORKS?
      rankedSymbols[index] = rankedSymbols[index - 1];
	  --index;
    }
    rankedSymbols[0] = value;
  }
}

//465
/**
	Decodes all prefix tables for one shared alphabet.
**/
static function HuffmanTreeGroupDecode(group:HuffmanTreeGroup,
                                           decoderState:BrotliState) {
  //switch (decoderState.sub_state[0]) {
    if(decoderState.sub_state[0]== BROTLI_STATE_SUB_NONE) {
      decoderState.next = group.codes;
      decoderState.htree_index = 0;
      decoderState.sub_state[0] = BROTLI_STATE_SUB_TREE_GROUP;
      /* No break, continue to next state. */
	}
    if(decoderState.sub_state[0]== BROTLI_STATE_SUB_TREE_GROUP) {
	  var next_off:Int = 0;
      while (decoderState.htree_index < group.num_htrees) {
        var table_size:Array<Int>=[];
		//														  &
        var result:BrotliResult =
            ReadHuffmanCode(group.alphabet_size, decoderState.next,next_off, table_size, decoderState);
        if (result != BROTLI_RESULT_SUCCESS) return result;
        group.htrees[decoderState.htree_index] = decoderState.next;
		group.htrees_off[decoderState.htree_index] = next_off;//TODO:COPY?
        next_off += table_size[0];
        if (table_size[0] == 0) {
          return BROTLI_FAILURE();
        }
        ++decoderState.htree_index;
      }
      decoderState.sub_state[0] = BROTLI_STATE_SUB_NONE;
      return BROTLI_RESULT_SUCCESS;
	}
    //default:
    //  return BROTLI_FAILURE();  /* unknown state */
  //}

  return BROTLI_FAILURE();
}

//495
/**
	Decodes context-to-tree indices, expanding zero runs and reversing move-to-front when enabled.
**/
static function DecodeContextMap(context_map_size:Int,
                                 num_htrees:Array<Int>,
                                 context_map:Array<Vector<UInt>>,//uint8_t**
								 //context_map_off:Int,//uint8_t**
                                 decoderState:BrotliState) {
  var bitReader:BrotliBitReader = decoderState.bitReader;
  var result:BrotliResult = BROTLI_RESULT_SUCCESS;
  var use_rle_for_zeros:Int;

  //switch(decoderState.sub_state[0]) {
    if(decoderState.sub_state[0]== BROTLI_STATE_SUB_NONE) {
      if (!BrotliReadMoreInput(bitReader)) {
        return BROTLI_RESULT_NEEDS_MORE_INPUT;
      }
      num_htrees[0] = DecodeVarLenUint8(bitReader) + 1;

      decoderState.context_index = 0;

      BROTLI_LOG_UINT(context_map_size);
      BROTLI_LOG_UINT(num_htrees[0]);

      context_map[0] = mallocUInt(context_map_size);
      if (context_map[0].length == 0) {
        return BROTLI_FAILURE();
      }
      if (num_htrees[0] <= 1) {
        memset(context_map[0], 0, 0, context_map_size);
        return BROTLI_RESULT_SUCCESS;
      }

      use_rle_for_zeros = BrotliReadBits(bitReader, 1);
      if (use_rle_for_zeros==1) {
        decoderState.max_run_length_prefix = BrotliReadBits(bitReader, 4) + 1;
      } else {
        decoderState.max_run_length_prefix = 0;
      }
      decoderState.context_map_table = malloc2(HuffmanCode,
          BROTLI_HUFFMAN_MAX_TABLE_SIZE);//TODO:malloc * sizeof(*decoderState.context_map_table)
      if (decoderState.context_map_table == null) {
        return BROTLI_FAILURE();
      }
      decoderState.sub_state[0] = BROTLI_STATE_SUB_CONTEXT_MAP_HUFFMAN;
	}
      /* No break, continue to next state. */
    if(decoderState.sub_state[0]== BROTLI_STATE_SUB_CONTEXT_MAP_HUFFMAN) {
      result = ReadHuffmanCode(num_htrees[0] + decoderState.max_run_length_prefix,
                               decoderState.context_map_table, 0, null, decoderState);
      if (result != BROTLI_RESULT_SUCCESS) return result;
      decoderState.sub_state[0] = BROTLI_STATE_SUB_CONTEXT_MAPS;
	}
      /* No break, continue to next state. */
    if(decoderState.sub_state[0]== BROTLI_STATE_SUB_CONTEXT_MAPS) {
      while (decoderState.context_index < context_map_size) {
        var code:Int;
        if (!BrotliReadMoreInput(bitReader)) {
          return BROTLI_RESULT_NEEDS_MORE_INPUT;
        }
        code = ReadSymbol(decoderState.context_map_table, 0, bitReader);
        if (code == 0) {
          (context_map[0])[decoderState.context_index] = 0;
          ++decoderState.context_index;
        } else if (code <= decoderState.max_run_length_prefix) {
          var reps:Int = 1 + (1 << code) + BrotliReadBits(bitReader, code);
          while (--reps>0) {//TODO:>=
            if (decoderState.context_index >= context_map_size) {
              return BROTLI_FAILURE();
            }
            (context_map[0])[decoderState.context_index] = 0;
            ++decoderState.context_index;
          }
        } else {
          (context_map[0])[decoderState.context_index] =
              (code - decoderState.max_run_length_prefix);
          ++decoderState.context_index;
        }
      }
      if (BrotliReadBits(bitReader, 1)==1) {
        InverseMoveToFrontTransform(context_map[0], context_map_size);
      }
      //free(decoderState.context_map_table);
      decoderState.context_map_table = null;
      decoderState.sub_state[0] = BROTLI_STATE_SUB_NONE;
      return BROTLI_RESULT_SUCCESS;
	}
    //default:
    //  return BROTLI_FAILURE();  /* unknown state */
  //}

  return BROTLI_FAILURE();
}

/**
	Reads the next block type, resolving special symbols against its two recent types.
**/
static function DecodeBlockType(max_block_type:Int,
                                          trees:Vector<HuffmanCode>,//*
                                          tree_type:Int,
                                          block_types:Vector<Int>,
                                          ringbuffers:Vector<Int>,
                                          indexes:Vector<Int>,
                                          bitReader:BrotliBitReader) {
  var ringbuffer:Vector<Int> = ringbuffers;
  var ringbuffer_off:Int = tree_type * 2;//+
  var index:Vector<Int> = indexes;
  var index_off:Int = tree_type;//+
  var type_code:Int =
      ReadSymbol(trees,(tree_type * BROTLI_HUFFMAN_MAX_TABLE_SIZE), bitReader);
  var block_type:Int;
  if (type_code == 0) {
    block_type = ringbuffer[ringbuffer_off+(index[index_off] & 1)];
  } else if (type_code == 1) {
    block_type = ringbuffer[ringbuffer_off+((index[index_off] - 1) & 1)] + 1;
  } else {
    block_type = type_code - 2;
  }
  if (block_type >= max_block_type) {
    block_type -= max_block_type;
  }
  block_types[tree_type] = block_type;
  ringbuffer[ringbuffer_off+((index[index_off]) & 1)] = block_type;
  index[index_off]+=1;

}

//609
/* Decodes the block type and updates the state for literal context. */
/**
	Updates the literal block type, length and context-table selection.
**/
static function DecodeBlockTypeWithContext(decoderState:BrotliState,
                                                     bitReader:BrotliBitReader) {
  DecodeBlockType(decoderState.num_block_types[0],
                  decoderState.block_type_trees, 0,
                  decoderState.block_type, decoderState.block_type_rb,
                  decoderState.block_type_rb_index, bitReader);
  decoderState.block_length[0] = ReadBlockLength(decoderState.block_len_trees, 0, bitReader);
  decoderState.context_offset = decoderState.block_type[0] << kLiteralContextBits;
  decoderState.context_map_slice = decoderState.context_map;
  decoderState.context_map_slice_off = decoderState.context_map_off + decoderState.context_offset;
  decoderState.literal_htree_index = decoderState.context_map_slice[decoderState.context_map_slice_off+0];
  decoderState.context_mode = decoderState.context_modes[decoderState.block_type[0]];
  decoderState.context_lookup_offset1 = kContextLookupOffsets[decoderState.context_mode];
  decoderState.context_lookup_offset2 = kContextLookupOffsets[decoderState.context_mode + 1];
}

/*
 * The slack after the ring buffer'decoderState end. A dictionary word is written whole
 * where the output stands (prefix, word and suffix), and whatever of it
 * lands past the end is copied to the start afterwards.
 */
static inline var kRingBufferWriteAheadSlack:Int = 128;

/* The least ring buffer allocated. */
static inline var kMinRingBufferSize:Int = 1024;

/*
 * Makes the ring buffer big enough to take this meta-block without wrapping,
 * up to the window.
 *
 * It does not allocate the whole window the stream header asks for,
 * 1 << WBITS, at the first meta-block, as the C reference decoder does
 * (16 MB for an eighteen-byte request body). It starts at what the output
 * so far and this meta-block need, and doubles as they grow, so it is never
 * much more than the output, which the caller'decoderState limit has already bounded
 * by the time this runs.
 *
 * It grows only while it is smaller than the window, and while it is smaller
 * than the window it has never wrapped: it is always larger than everything
 * decoded so far, so nothing has been flushed yet and [0, outputPosition) is copied
 * across as it stands.
 */
static function BrotliEnsureRingBuffer(decoderState:BrotliState, outputPosition:Int):Void {
  var window:Int = 1 << decoderState.window_bits;
  if (decoderState.ringbuffer != null && decoderState.ringbuffer_size >= window) {
    return;
  }
  // One more than the bytes up to the end of this meta-block, so that its
  // last byte does not land in the final slot, which is what flushes.
  var needed:Int = outputPosition + decoderState.meta_block_remaining_len + 1;
  var size:Int = decoderState.ringbuffer != null ? decoderState.ringbuffer_size : kMinRingBufferSize;
  while (size < needed && size < window) {
    size <<= 1;
  }
  if (size > window) {
    size = window;
  }
  if (decoderState.ringbuffer != null && size == decoderState.ringbuffer_size) {
    return;
  }
  var grown:Bytes = Bytes.alloc(size + kRingBufferWriteAheadSlack);
  if (decoderState.ringbuffer != null && outputPosition > 0) {
    grown.blit(0, decoderState.ringbuffer, 0, outputPosition);
  }
  decoderState.ringbuffer = grown;
  decoderState.ringbuffer_size = size;
  decoderState.ringbuffer_mask = size - 1;
  decoderState.ringbuffer_end_off = size;
}

/*
 * Copies an uncompressed meta-block from the input to the ring buffer,
 * flushing the ring buffer to the output each time it fills.
 *
 * After JumpToByteBoundary the reader sits on a byte, so the block is the
 * next meta_block_remaining_len bytes of the stream, beginning with any
 * already loaded into val_; the reader is pointed past them afterwards.
 */
static function CopyUncompressedBlockToOutput(output:BrotliOutput,
                                           outputPosition:Int,
                                           decoderState:BrotliState):BrotliResult {
  var bitReader:BrotliBitReader = decoderState.bitReader;
  var unread:Int = cast (32 - bitReader.bit_pos_);
  var start:Int = bitReader.pos_ - (unread >> 3);
  var remaining:Int = decoderState.meta_block_remaining_len;
  if (remaining > bitReader.end_ - start) {
    return BROTLI_FAILURE();
  }
  var bufferSize:Int = decoderState.ringbuffer_size;
  while (remaining > 0) {
    var bufferPosition:Int = outputPosition & decoderState.ringbuffer_mask;
    var bytesToCopy:Int = bufferSize - bufferPosition;
    if (bytesToCopy > remaining) {
      bytesToCopy = remaining;
    }
    decoderState.ringbuffer.blit(bufferPosition, bitReader.input_, start, bytesToCopy);
    start += bytesToCopy;
    outputPosition += bytesToCopy;
    remaining -= bytesToCopy;
    if (bufferPosition + bytesToCopy == bufferSize) {
      BrotliWrite(output, decoderState.ringbuffer, 0, bufferSize);
    }
  }
  decoderState.meta_block_remaining_len = 0;
  BrotliResetBitReader(bitReader, start);
  return BROTLI_RESULT_SUCCESS;
}




	/*
	 * Decodes the whole of `input` into `output`. The stream is always complete
	 * here, so running out of input is a failure rather than a pause.
	 */
	/**
		Runs the decoder state machine across headers, meta-blocks, literals and copies, flushing bytes to the bounded output.
	**/
	static function BrotliDecompressStreaming(input:Bytes, output:BrotliOutput,
										   decoderState:BrotliState):BrotliResult {
	  var context:UInt;//uint8_t
	  var outputPosition:Int = decoderState.outputPosition;
	  var i = decoderState.loop_counter;
	  var result:BrotliResult = BROTLI_RESULT_SUCCESS;
	  var bitReader:BrotliBitReader = decoderState.bitReader;
	  var initial_remaining_len:Int;
	  var bytes_copied:Int;
	  var num_written:Int;

	  /* State machine */
	  while (true) {
		if (result != BROTLI_RESULT_SUCCESS) {
		  if (result == BROTLI_RESULT_NEEDS_MORE_INPUT) {
			BROTLI_LOG("Unexpected end of input. State: "+ decoderState.state+"\n");
			result = BROTLI_FAILURE();
		  }
		  break;  /* Fail, or partial data. */
		}

		//switch (decoderState.state) {
		  if(decoderState.state== BROTLI_STATE_UNINITED){
			outputPosition = 0;
			decoderState.input_end = 0;
			decoderState.window_bits = 0;
			decoderState.max_distance = 0;
			decoderState.dist_rb[0] = 16;
			decoderState.dist_rb[1] = 15;
			decoderState.dist_rb[2] = 11;
			decoderState.dist_rb[3] = 4;
			decoderState.dist_rb_idx = 0;
			decoderState.prev_byte1 = 0;
			decoderState.prev_byte2 = 0;
			decoderState.block_type_trees = null;
			decoderState.block_len_trees = null;

			BrotliInitBitReader(bitReader, input, 0, input.length);

			decoderState.state = BROTLI_STATE_BITREADER_WARMUP;
		  }
			/* No break, continue to next state */
		  if(decoderState.state== BROTLI_STATE_BITREADER_WARMUP){
			if (!BrotliWarmupBitReader(bitReader)) {
			  result = BROTLI_RESULT_NEEDS_MORE_INPUT;
			  continue;
			}
			/* Decode window size. */
			decoderState.window_bits = DecodeWindowBits(bitReader);
			if (decoderState.window_bits == 9) {
			  /* Value 9 is reserved for future use. */
			  result = BROTLI_FAILURE();
			  continue;
			}
			decoderState.max_backward_distance = (1 << decoderState.window_bits) - 16;

			decoderState.block_type_trees = malloc2(HuffmanCode,
				3 * BROTLI_HUFFMAN_MAX_TABLE_SIZE);
			decoderState.block_len_trees = malloc2(HuffmanCode,
				3 * BROTLI_HUFFMAN_MAX_TABLE_SIZE);
			if (decoderState.block_type_trees == null || decoderState.block_len_trees == null) {
			  result = BROTLI_FAILURE();
			  continue;
			}

			decoderState.state = BROTLI_STATE_METABLOCK_BEGIN;
		  }
			/* No break, continue to next state */
		  if(decoderState.state== BROTLI_STATE_METABLOCK_BEGIN){
			if (decoderState.input_end!=0) {
			  decoderState.partially_written = 0;
			  decoderState.state = BROTLI_STATE_DONE;
			  continue;
			}
			decoderState.meta_block_remaining_len = 0;
			decoderState.block_length[0] = 1 << 28;
			decoderState.block_length[1] = 1 << 28;
			decoderState.block_length[2] = 1 << 28;
			decoderState.block_type[0] = 0;
			decoderState.num_block_types[0] = 1;
			decoderState.num_block_types[1] = 1;
			decoderState.num_block_types[2] = 1;
			decoderState.block_type_rb[0] = 0;
			decoderState.block_type_rb[1] = 1;
			decoderState.block_type_rb[2] = 0;
			decoderState.block_type_rb[3] = 1;
			decoderState.block_type_rb[4] = 0;
			decoderState.block_type_rb[5] = 1;
			decoderState.block_type_rb_index[0] = 0;
			decoderState.context_map = null;
			decoderState.context_modes = null;
			decoderState.dist_context_map = null;
			decoderState.context_offset = 0;
			decoderState.context_map_slice = null;
			decoderState.context_map_slice_off = 0;
			decoderState.literal_htree_index = 0;
			decoderState.dist_context_offset = 0;
			decoderState.dist_context_map_slice = null;
			decoderState.dist_context_map_slice_off = 0;
			decoderState.dist_htree_index = 0;
			decoderState.context_lookup_offset1 = 0;
			decoderState.context_lookup_offset2 = 0;
			for (i in 0...3) {
			  decoderState.hgroup[i].codes = null;
			  decoderState.hgroup[i].htrees = null;
			}
			decoderState.state = BROTLI_STATE_METABLOCK_HEADER_1;
		  }
			/* No break, continue to next state */
		  if(decoderState.state== BROTLI_STATE_METABLOCK_HEADER_1){
			if (!BrotliReadMoreInput(bitReader)) {
			  result = BROTLI_RESULT_NEEDS_MORE_INPUT;
			  continue;
			}
			BROTLI_LOG_UINT(outputPosition);
			var meta_block_remaining_len:Array<Int> = [decoderState.meta_block_remaining_len];
			var input_end:Array<Int> = [decoderState.input_end];
			var is_metadata:Array<Int> = [decoderState.is_metadata];
			var is_uncompressed:Array<Int> = [decoderState.is_uncompressed];
			if (!DecodeMetaBlockLength(bitReader,
									   meta_block_remaining_len,//&
									   input_end,//&
									   is_metadata,//&
									   is_uncompressed)) {//&
			  result = BROTLI_FAILURE();
			  continue;
			}
			decoderState.meta_block_remaining_len = meta_block_remaining_len[0];
			decoderState.input_end = input_end[0];
			decoderState.is_metadata = is_metadata[0];
			decoderState.is_uncompressed = is_uncompressed[0];
			BROTLI_LOG_UINT(decoderState.meta_block_remaining_len);
			if (decoderState.is_metadata != 1 && decoderState.meta_block_remaining_len > 0) {
			  // A meta-block states its length before a byte of it is decoded,
			  // so one that would take the output past the limit is refused
			  // here, before the ring buffer grows to hold it. Written as a
			  // difference because the sum could wrap.
			  if (decoderState.output_limit > 0 && decoderState.meta_block_remaining_len > decoderState.output_limit - decoderState.produced) {
				throw BrotliOutput.exceeded(decoderState.output_limit);
			  }
			  decoderState.produced += decoderState.meta_block_remaining_len;
			  BrotliEnsureRingBuffer(decoderState, outputPosition);
			}

			if (decoderState.is_metadata==1) {
			  if (!JumpToByteBoundary(decoderState.bitReader)) {
				result = BROTLI_FAILURE();
				continue;
			  }
			  decoderState.state = BROTLI_STATE_METADATA;
			  continue;
			}
			if (decoderState.meta_block_remaining_len == 0) {
			  decoderState.state = BROTLI_STATE_METABLOCK_DONE;
			  continue;
			}
			if (decoderState.is_uncompressed==1) {
			  if (!JumpToByteBoundary(decoderState.bitReader)) {
				result = BROTLI_FAILURE();
				continue;
			  }
			  decoderState.state = BROTLI_STATE_UNCOMPRESSED;
			  continue;
			}
			i = 0;
			decoderState.state = BROTLI_STATE_HUFFMAN_CODE_0;
			continue;
		  }
		  if(decoderState.state== BROTLI_STATE_UNCOMPRESSED){
			initial_remaining_len = decoderState.meta_block_remaining_len;
			/* outputPosition is given as argument since decoderState.outputPosition is only updated at the end. */
			result = CopyUncompressedBlockToOutput(output, outputPosition, decoderState);
			bytes_copied = initial_remaining_len - decoderState.meta_block_remaining_len;
			outputPosition += bytes_copied;
			if (bytes_copied > 0) {
			  decoderState.prev_byte2 = bytes_copied == 1 ? decoderState.prev_byte1 :
				  decoderState.ringbuffer.get((outputPosition - 2) & decoderState.ringbuffer_mask);
			  decoderState.prev_byte1 = decoderState.ringbuffer.get((outputPosition - 1) & decoderState.ringbuffer_mask);
			}
			if (result != BROTLI_RESULT_SUCCESS) continue;
			decoderState.state = BROTLI_STATE_METABLOCK_DONE;
			continue;
		  }
		  if(decoderState.state== BROTLI_STATE_METADATA){
			while (decoderState.meta_block_remaining_len > 0) {
			  if (!BrotliReadMoreInput(decoderState.bitReader)) {
				// `break`, as in the C this was ported from. `continue` would
				// re-test the same unchanged length and ask for input that is
				// never coming: four bytes declaring a metadata block and then
				// ending would hold the thread in this loop for good,
				// allocating nothing, so no output ceiling would ever trip.
				result = BROTLI_RESULT_NEEDS_MORE_INPUT;
				break;
			  }
			  /* Read one byte and ignore it. */
			  BrotliReadBits( decoderState.bitReader, 8);
			  --decoderState.meta_block_remaining_len;
			}
			// Advance only once the whole block has been skipped; the check at
			// the top of the loop turns running out of input into a failure.
			if (result == BROTLI_RESULT_SUCCESS) {
			  decoderState.state = BROTLI_STATE_METABLOCK_DONE;
			}
			continue;
		  }
		  if(decoderState.state== BROTLI_STATE_HUFFMAN_CODE_0){
			if (i >= 3) {
			  BROTLI_LOG_UINT(decoderState.num_block_types[0]);
			  BROTLI_LOG_UINT(decoderState.num_block_types[1]);
			  BROTLI_LOG_UINT(decoderState.num_block_types[2]);
			  BROTLI_LOG_UINT(decoderState.block_length[0]);
			  BROTLI_LOG_UINT(decoderState.block_length[1]);
			  BROTLI_LOG_UINT(decoderState.block_length[2]);

			  decoderState.state = BROTLI_STATE_METABLOCK_HEADER_2;
			  continue;
			}
			decoderState.num_block_types[i] = DecodeVarLenUint8(bitReader) + 1;
			decoderState.state = BROTLI_STATE_HUFFMAN_CODE_1;
			/* No break, continue to next state */
		  }
		  if(decoderState.state== BROTLI_STATE_HUFFMAN_CODE_1){
			if (decoderState.num_block_types[i] >= 2) {
			  result = ReadHuffmanCode(decoderState.num_block_types[i] + 2,
				  decoderState.block_type_trees,(i * BROTLI_HUFFMAN_MAX_TABLE_SIZE),
				  null, decoderState);
			  if (result != BROTLI_RESULT_SUCCESS) continue;
			  decoderState.state = BROTLI_STATE_HUFFMAN_CODE_2;
			} else {
			  i++;
			  decoderState.state = BROTLI_STATE_HUFFMAN_CODE_0;
			  continue;
			}
			/* No break, continue to next state */
		  }
		  if(decoderState.state== BROTLI_STATE_HUFFMAN_CODE_2){
			result = ReadHuffmanCode(kNumBlockLengthCodes,
				decoderState.block_len_trees,(i * BROTLI_HUFFMAN_MAX_TABLE_SIZE),
				null, decoderState);
			if (result != BROTLI_RESULT_SUCCESS) break;
			decoderState.block_length[i] = ReadBlockLength(
				decoderState.block_len_trees,(i * BROTLI_HUFFMAN_MAX_TABLE_SIZE), bitReader);
			decoderState.block_type_rb_index[i] = 1;
			i++;
			decoderState.state = BROTLI_STATE_HUFFMAN_CODE_0;
			continue;
		  }
		  if(decoderState.state== BROTLI_STATE_METABLOCK_HEADER_2){
			/* We need up to 256 * 2 + 6 bits, this fits in 128 bytes. */
			if (!BrotliReadInputAmount(bitReader, 128)) {
			  result = BROTLI_RESULT_NEEDS_MORE_INPUT;
			  continue;
			}
			decoderState.distance_postfix_bits = BrotliReadBits(bitReader, 2);
			decoderState.num_direct_distance_codes = NUM_DISTANCE_SHORT_CODES +
				(BrotliReadBits(bitReader, 4) << decoderState.distance_postfix_bits);
			decoderState.distance_postfix_mask = (1 << decoderState.distance_postfix_bits) - 1;
			decoderState.num_distance_codes = (decoderState.num_direct_distance_codes +
								  (48 << decoderState.distance_postfix_bits));
			decoderState.context_modes = mallocUInt(decoderState.num_block_types[0]);
			if (decoderState.context_modes.length == 0) {
			  result = BROTLI_FAILURE();
			  continue;
			}
			for (i in 0...decoderState.num_block_types[0]) {
			  decoderState.context_modes[i] = (BrotliReadBits(bitReader, 2) << 1);
			  BROTLI_LOG_ARRAY_INDEX(decoderState.context_modes, i);
			}
			BROTLI_LOG_UINT(decoderState.num_direct_distance_codes);
			BROTLI_LOG_UINT(decoderState.distance_postfix_bits);
			decoderState.state = BROTLI_STATE_CONTEXT_MAP_1;
			/* No break, continue to next state */
		  }
		  if(decoderState.state== BROTLI_STATE_CONTEXT_MAP_1){
			  var num_literal_htrees = [decoderState.num_literal_htrees]; var context_map = [decoderState.context_map];
			result = DecodeContextMap(decoderState.num_block_types[0] << kLiteralContextBits,
									  num_literal_htrees, context_map, decoderState);
			decoderState.num_literal_htrees = num_literal_htrees[0]; decoderState.context_map = context_map[0];decoderState.context_map_off = 0;

			// Only a map that decoded may be scanned: when the input runs
			// out before it, the map was never allocated, and reading it
			// would be null, natively a crash rather than an exception.
			if (result != BROTLI_RESULT_SUCCESS) continue;

			decoderState.trivial_literal_context = 1;
			for (i in 0...(decoderState.num_block_types[0] << kLiteralContextBits)) {
			  if (decoderState.context_map[i] != ((i >> kLiteralContextBits) : UInt)) {
				decoderState.trivial_literal_context = 0;
				break;
			  }
			}
			decoderState.state = BROTLI_STATE_CONTEXT_MAP_2;
			/* No break, continue to next state */
		  }
		  if(decoderState.state== BROTLI_STATE_CONTEXT_MAP_2){
			  var num_dist_htrees = [decoderState.num_dist_htrees]; var dist_context_map = [decoderState.dist_context_map];
			result = DecodeContextMap(decoderState.num_block_types[2] << kDistanceContextBits,
									  num_dist_htrees, dist_context_map, decoderState);
			decoderState.num_dist_htrees = num_dist_htrees[0]; decoderState.dist_context_map = dist_context_map[0];decoderState.dist_context_map_off = 0;//TODO:
			if (result != BROTLI_RESULT_SUCCESS) continue;

			BrotliHuffmanTreeGroupInit(decoderState.hgroup[0], kNumLiteralCodes,
									   decoderState.num_literal_htrees);
			BrotliHuffmanTreeGroupInit(decoderState.hgroup[1], kNumInsertAndCopyCodes,
									   decoderState.num_block_types[1]);
			BrotliHuffmanTreeGroupInit(decoderState.hgroup[2], decoderState.num_distance_codes,
									   decoderState.num_dist_htrees);
			i = 0;
			decoderState.state = BROTLI_STATE_TREE_GROUP;
			/* No break, continue to next state */
		  }
		  if(decoderState.state== BROTLI_STATE_TREE_GROUP){
			result = HuffmanTreeGroupDecode(decoderState.hgroup[i], decoderState);
			if (result != BROTLI_RESULT_SUCCESS) continue;
			i++;

			if (i >= 3) {
			  decoderState.context_map_slice = decoderState.context_map;
			  decoderState.context_map_slice_off = decoderState.context_map_off;
			  decoderState.dist_context_map_slice = decoderState.dist_context_map;
			  decoderState.dist_context_map_slice_off = decoderState.dist_context_map_off;
			  decoderState.context_mode = decoderState.context_modes[decoderState.block_type[0]];
			  decoderState.context_lookup_offset1 = kContextLookupOffsets[decoderState.context_mode];
			  decoderState.context_lookup_offset2 =
				  kContextLookupOffsets[decoderState.context_mode + 1];
			  decoderState.htree_command = decoderState.hgroup[1].htrees[0];//TODO:OFFSET?
			  decoderState.htree_command_off = decoderState.hgroup[1].htrees_off[0];

			  decoderState.state = BROTLI_STATE_BLOCK_BEGIN;
			  continue;
			}

			continue;
		  }
		  if(decoderState.state== BROTLI_STATE_BLOCK_BEGIN){
	 /* Block decoding is the inner loop, jumping with goto makes it 3% faster */
	 //BlockBegin:
			if (!BrotliReadMoreInput(bitReader)) {
			  result = BROTLI_RESULT_NEEDS_MORE_INPUT;
			  continue;
			}
			if (decoderState.meta_block_remaining_len <= 0) {
			  /* Protect outputPosition from overflow, wrap it around at every GB of input. */
			  outputPosition &= 0x3fffffff;

			  /* Next metablock, if any */
			  decoderState.state = BROTLI_STATE_METABLOCK_DONE;
			  continue;
			}

			if (decoderState.block_length[1] == 0) {
			  DecodeBlockType(decoderState.num_block_types[1],
							  decoderState.block_type_trees, 1,
							  decoderState.block_type, decoderState.block_type_rb,
							  decoderState.block_type_rb_index, bitReader);
			  decoderState.block_length[1] = ReadBlockLength(
			  //&
				  decoderState.block_len_trees,(BROTLI_HUFFMAN_MAX_TABLE_SIZE), bitReader);
			  decoderState.htree_command = decoderState.hgroup[1].htrees[decoderState.block_type[1]];
			  decoderState.htree_command_off = decoderState.hgroup[1].htrees_off[decoderState.block_type[1]];
			}
			decoderState.block_length[1]-=1;
			decoderState.cmd_code = ReadSymbol(decoderState.htree_command,decoderState.htree_command_off, bitReader);
			decoderState.range_idx = decoderState.cmd_code >> 6;
			if (decoderState.range_idx >= 2) {
			  decoderState.range_idx -= 2;
			  decoderState.distance_code = -1;
			} else {
			  decoderState.distance_code = 0;
			}
			decoderState.insert_code =
				kInsertRangeLut[decoderState.range_idx] + ((decoderState.cmd_code >> 3) & 7);
			decoderState.copy_code = kCopyRangeLut[decoderState.range_idx] + (decoderState.cmd_code & 7);
			decoderState.insert_length = kInsertLengthPrefixCode[decoderState.insert_code].offset +
				BrotliReadBits(bitReader,
									kInsertLengthPrefixCode[decoderState.insert_code].nbits);
			decoderState.copy_length = kCopyLengthPrefixCode[decoderState.copy_code].offset +
				BrotliReadBits(bitReader, kCopyLengthPrefixCode[decoderState.copy_code].nbits);
			BROTLI_LOG_UINT(decoderState.insert_length);
			BROTLI_LOG_UINT(decoderState.copy_length);
			BROTLI_LOG_UINT(decoderState.distance_code);

			// More literals than the meta-block has left is a stream that
			// lied about its length. Checked before they are written, which
			// would pass the end the ring buffer was sized for.
			if (decoderState.insert_length > decoderState.meta_block_remaining_len) {
			  result = BROTLI_FAILURE();
			  continue;
			}

			i = 0;
			decoderState.state = BROTLI_STATE_BLOCK_INNER;
			/* No break, go to next state */
		  }
		  if(decoderState.state== BROTLI_STATE_BLOCK_INNER){
			if (decoderState.trivial_literal_context==1) {
			  while (i < decoderState.insert_length) {
				if (!BrotliReadMoreInput(bitReader)) {
				  result = BROTLI_RESULT_NEEDS_MORE_INPUT;
				  break;
				}
				if (decoderState.block_length[0] == 0) {
				  DecodeBlockTypeWithContext(decoderState, bitReader);
				}

				decoderState.ringbuffer.set(outputPosition & decoderState.ringbuffer_mask, ReadSymbol(
					decoderState.hgroup[0].htrees[decoderState.literal_htree_index],decoderState.hgroup[0].htrees_off[decoderState.literal_htree_index], bitReader));

				decoderState.block_length[0]-=1;
				BROTLI_LOG_UINT(decoderState.literal_htree_index);
				if ((outputPosition & decoderState.ringbuffer_mask) == decoderState.ringbuffer_mask) {
				  decoderState.partially_written = 0;
				  decoderState.state = BROTLI_STATE_BLOCK_INNER_WRITE;
				  break;
				}
				/* Modifications to this code shold be reflected in
				BROTLI_STATE_BLOCK_INNER_WRITE case */
				++outputPosition;
				++i;
			  }
			} else {
			  var previousByte:UInt = decoderState.prev_byte1;//uint8_t
			  var secondPreviousByte:UInt = decoderState.prev_byte2;//uint8_t
			  while (i < decoderState.insert_length) {
				if (!BrotliReadMoreInput(bitReader)) {
				  result = BROTLI_RESULT_NEEDS_MORE_INPUT;
				  break;
				}
				if (decoderState.block_length[0] == 0) {
				  DecodeBlockTypeWithContext(decoderState, bitReader);
				}

				context =
					(kContextLookup[decoderState.context_lookup_offset1 + previousByte] |
					 kContextLookup[decoderState.context_lookup_offset2 + secondPreviousByte]);
				BROTLI_LOG_UINT(context);
				decoderState.literal_htree_index = decoderState.context_map_slice[decoderState.context_map_slice_off+context];
				decoderState.block_length[0]-=1;
				secondPreviousByte = previousByte;
				previousByte = ReadSymbol(
					decoderState.hgroup[0].htrees[decoderState.literal_htree_index],decoderState.hgroup[0].htrees_off[decoderState.literal_htree_index], bitReader);
				decoderState.ringbuffer.set(outputPosition & decoderState.ringbuffer_mask, previousByte);
				BROTLI_LOG_UINT(decoderState.literal_htree_index);
				if ((outputPosition & decoderState.ringbuffer_mask) == decoderState.ringbuffer_mask) {
				  decoderState.partially_written = 0;
				  decoderState.state = BROTLI_STATE_BLOCK_INNER_WRITE;
				  break;
				}
				/* Modifications to this code should be reflected in
				BROTLI_STATE_BLOCK_INNER_WRITE case */
				++outputPosition;
				++i;
			  }
			  decoderState.prev_byte1 = previousByte;
			  decoderState.prev_byte2 = secondPreviousByte;
			}
			if (result != BROTLI_RESULT_SUCCESS ||
				decoderState.state == BROTLI_STATE_BLOCK_INNER_WRITE) continue;

			decoderState.meta_block_remaining_len -= decoderState.insert_length;
			if (decoderState.meta_block_remaining_len <= 0) {
			  decoderState.state = BROTLI_STATE_METABLOCK_DONE;
			  continue;
			} else if (decoderState.distance_code < 0) {
			  decoderState.state = BROTLI_STATE_BLOCK_DISTANCE;
			} else {
			  decoderState.state = BROTLI_STATE_BLOCK_POST;
			  continue;
			}
		  }
			/* No break, go to next state */
		  if(decoderState.state== BROTLI_STATE_BLOCK_DISTANCE){
			if (!BrotliReadMoreInput(bitReader)) {
			  result = BROTLI_RESULT_NEEDS_MORE_INPUT;
			  continue;
			}
			BROTLI_DCHECK(decoderState.distance_code < 0);

			if (decoderState.block_length[2] == 0) {
			  DecodeBlockType(decoderState.num_block_types[2],
							  decoderState.block_type_trees, 2,
							  decoderState.block_type, decoderState.block_type_rb,
							  decoderState.block_type_rb_index, bitReader);
			  decoderState.block_length[2] = ReadBlockLength(
			  //&
				  decoderState.block_len_trees,(2 * BROTLI_HUFFMAN_MAX_TABLE_SIZE), bitReader);
			  decoderState.dist_context_offset = decoderState.block_type[2] << kDistanceContextBits;
			  decoderState.dist_context_map_slice =
				  decoderState.dist_context_map;
			  decoderState.dist_context_map_slice_off =
				  decoderState.dist_context_map_off + decoderState.dist_context_offset;
			}
			decoderState.block_length[2]-=1;
			context = (decoderState.copy_length > 4 ? 3 : decoderState.copy_length - 2);
			decoderState.dist_htree_index = decoderState.dist_context_map_slice[decoderState.dist_context_map_slice_off+context];
			decoderState.distance_code =
				ReadSymbol(decoderState.hgroup[2].htrees[decoderState.dist_htree_index],decoderState.hgroup[2].htrees_off[decoderState.dist_htree_index], bitReader);
			if (decoderState.distance_code >= decoderState.num_direct_distance_codes) {
			  var nbits:Int;
			  var postfix:Int;
			  var offset:Int;
			  decoderState.distance_code -= decoderState.num_direct_distance_codes;
			  postfix = decoderState.distance_code & decoderState.distance_postfix_mask;
			  decoderState.distance_code >>= decoderState.distance_postfix_bits;
			  nbits = (decoderState.distance_code >> 1) + 1;
			  offset = ((2 + (decoderState.distance_code & 1)) << nbits) - 4;
			  decoderState.distance_code = decoderState.num_direct_distance_codes +
				  ((offset + BrotliReadBits(bitReader, nbits)) <<
				   decoderState.distance_postfix_bits) + postfix;
			}
			decoderState.state = BROTLI_STATE_BLOCK_POST;
		  }
			/* No break, go to next state */
		  if(decoderState.state== BROTLI_STATE_BLOCK_POST){
			if (!BrotliReadMoreInput(bitReader)) {
			  result = BROTLI_RESULT_NEEDS_MORE_INPUT;
			  continue;
			}
			/* Convert the distance code to the actual distance by possibly */
			/* looking up past distnaces from the decoderState.ringbuffer. */
			decoderState.distance =
				TranslateShortCodes(decoderState.distance_code, decoderState.dist_rb, decoderState.dist_rb_idx);
			if (decoderState.distance < 0) {
			  result = BROTLI_FAILURE();
			  continue;
			}
			BROTLI_LOG_UINT(decoderState.distance);

			if (outputPosition < decoderState.max_backward_distance &&
				decoderState.max_distance != decoderState.max_backward_distance) {
			  decoderState.max_distance = outputPosition;
			} else {
			  decoderState.max_distance = decoderState.max_backward_distance;
			}

			decoderState.copy_dst_off = outputPosition & decoderState.ringbuffer_mask;

			if (decoderState.distance > decoderState.max_distance) {
			  if (decoderState.copy_length >= kMinDictionaryWordLength &&
				  decoderState.copy_length <= kMaxDictionaryWordLength) {
				var offset:Int = kBrotliDictionaryOffsetsByLength[decoderState.copy_length];
				var word_id:Int = decoderState.distance - decoderState.max_distance - 1;
				var shift:Int = kBrotliDictionarySizeBitsByLength[decoderState.copy_length];
				var mask:Int = (1 << shift) - 1;
				var word_idx:Int = word_id & mask;
				var transform_idx:Int = word_id >> shift;
				offset += word_idx * decoderState.copy_length;
				if (transform_idx < kNumTransforms) {
				  var word = kBrotliDictionary;//const uint8_t*
				  var word_off = offset;
				  var writtenLength:Int = TransformDictionaryWord(
					  decoderState.ringbuffer, decoderState.copy_dst_off, word, word_off, decoderState.copy_length, transform_idx);
				  decoderState.copy_dst_off += writtenLength;
				  outputPosition += writtenLength;
				  decoderState.meta_block_remaining_len -= writtenLength;
				  if (decoderState.copy_dst_off >= decoderState.ringbuffer_end_off) {
					// The word ran past the end into the slack: flush the ring
					// buffer, then move what overhung to its start.
					BrotliWrite(output, decoderState.ringbuffer, 0, decoderState.ringbuffer_size);
					decoderState.ringbuffer.blit(0, decoderState.ringbuffer, decoderState.ringbuffer_end_off,
						   (decoderState.copy_dst_off - decoderState.ringbuffer_end_off));
				  }
				} else {
				  BROTLI_LOG(("Invalid backward reference. outputPosition: "+outputPosition+" distance: "+decoderState.distance+" "+
						 "len: "+decoderState.copy_length+" bytes left: "+decoderState.meta_block_remaining_len+"\n"
					  ));
				  result = BROTLI_FAILURE();
				  continue;
				}
			  } else {
				BROTLI_LOG(("Invalid backward reference. outputPosition: "+outputPosition+" distance: "+decoderState.distance+" "+
					   "len: "+decoderState.copy_length+" bytes left: "+decoderState.meta_block_remaining_len+"\n"
					   ));
				result = BROTLI_FAILURE();
				continue;
			  }
			} else {
			  if (decoderState.distance_code > 0) {
				decoderState.dist_rb[decoderState.dist_rb_idx & 3] = decoderState.distance;
				++decoderState.dist_rb_idx;
			  }

			  if (decoderState.copy_length > decoderState.meta_block_remaining_len) {
				BROTLI_LOG(("Invalid backward reference. outputPosition: "+outputPosition+" distance: "+decoderState.distance+" "+
					   "len: "+decoderState.copy_length+" bytes left: "+decoderState.meta_block_remaining_len+"\n"
					   ));
				result = BROTLI_FAILURE();
				continue;
			  }

			  // Byte by byte: a copy may overlap its own output, which is how
			  // a run is encoded. The output takes each full ring buffer
			  // whole or throws, so there is no partial write to resume.
			  var ring:Bytes = decoderState.ringbuffer;
			  var ring_mask:Int = decoderState.ringbuffer_mask;
			  var distance:Int = decoderState.distance;
			  for (k in 0...decoderState.copy_length) {
				ring.set(outputPosition & ring_mask, ring.get((outputPosition - distance) & ring_mask));
				if ((outputPosition & ring_mask) == ring_mask) {
				  BrotliWrite(output, ring, 0, decoderState.ringbuffer_size);
				}
				++outputPosition;
			  }
			  decoderState.meta_block_remaining_len -= decoderState.copy_length;
			}
			decoderState.state = BROTLI_STATE_BLOCK_POST_CONTINUE;//ADDED
		  }
			/* No break, continue to next state */
		  if(decoderState.state== BROTLI_STATE_BLOCK_POST_CONTINUE){
			/* When we get here, we must have inserted at least one literal and */
			/* made a copy of at least length two, therefore accessing the last 2 */
			/* bytes is valid. */
			decoderState.prev_byte1 = decoderState.ringbuffer.get((outputPosition - 1) & decoderState.ringbuffer_mask);
			decoderState.prev_byte2 = decoderState.ringbuffer.get((outputPosition - 2) & decoderState.ringbuffer_mask);
			decoderState.state = BROTLI_STATE_BLOCK_BEGIN;
		  }
			//goto BlockBegin;
		  if(decoderState.state== BROTLI_STATE_BLOCK_INNER_WRITE){
			// A literal filled the ring buffer'decoderState last slot: flush it, then
			// finish that step of the insert loop.
			BrotliWrite(output, decoderState.ringbuffer, 0, decoderState.ringbuffer_size);
			++outputPosition;
			++i;
			decoderState.state = BROTLI_STATE_BLOCK_INNER;
			continue;
		  }
		  if(decoderState.state== BROTLI_STATE_METABLOCK_DONE){
			// A meta-block that produced more than it declared (an insert
			// or a dictionary word running past its end) is invalid, as the
			// C decoder also decides.
			if (decoderState.meta_block_remaining_len < 0) {
			  result = BROTLI_FAILURE();
			  continue;
			}
			if (decoderState.context_modes != null) {
			  //free(decoderState.context_modes);
			  decoderState.context_modes = null;
			}
			if (decoderState.context_map != null) {
			  //free(decoderState.context_map);
			  decoderState.context_map = null;
			}
			if (decoderState.dist_context_map != null) {
			  //free(decoderState.dist_context_map);
			  decoderState.dist_context_map = null;
			}
			for (i in 0...3) {
			  BrotliHuffmanTreeGroupRelease(decoderState.hgroup[i]);//&
			  decoderState.hgroup[i].codes = null;
			  decoderState.hgroup[i].htrees = null;
			}
			decoderState.state = BROTLI_STATE_METABLOCK_BEGIN;
			continue;
		  }
		  if(decoderState.state== BROTLI_STATE_DONE){
			// Whatever the ring buffer holds past its last flush. It is not
			// allocated for a stream that produced nothing.
			if (decoderState.ringbuffer != null) {
			  BrotliWrite(output, decoderState.ringbuffer, 0, outputPosition & decoderState.ringbuffer_mask);
			}
			if (!JumpToByteBoundary(decoderState.bitReader)) {
			  result = BROTLI_FAILURE();
			}
			return result;
		  }
		  //default:
		//	BROTLI_LOG(("Unknown state "+decoderState.state+"\n"));
		//	result = BROTLI_FAILURE();
		//}
	  }

	  decoderState.outputPosition = outputPosition;
	  decoderState.loop_counter = i;
	  return result;
	}


	/**
		Decodes the whole byte stream into output. Returns one on success, zero on a decoding error, two for more required input or three for more required output. Exceeding the output limit raises an exception.
	**/
	static public function BrotliDecompress(input:Bytes, output:BrotliOutput):Int {
		var decoderState = new BrotliState();
		var result:BrotliResult;
		BrotliStateInit(decoderState);
		decoderState.output_limit = output.limit;
		result = BrotliDecompressStreaming(input, output, decoderState);
		//return 1;
		switch(result) {
			case BROTLI_RESULT_ERROR: return 0;
			case BROTLI_RESULT_SUCCESS : return 1;
			case BROTLI_RESULT_NEEDS_MORE_INPUT: return 2;
			case BROTLI_RESULT_NEEDS_MORE_OUTPUT: return 3;
		}
	}

}
