// Making RAM at home 1 bit memory acoustic delay line in odin

// The parameters are tunned for my room, a room with 4 meters by 3 meters or something like that.
// For a diferente room you may have to change some parameters and ajust the volume for your
// speakers, microphone and room.
// But for my room this works quite well.
// The idea is to use chirp signals in the air to represent memory bits come to me many time ago
// when I read how the RAMs from the 40's and 50's worked with mercury tubes that have a denser
// mediums that have slower sound velocity and that can have more bits in transit in each instante.
// As you can imagine this is just a fun thing to do, and at least in the forsing future the memory
// fabs of Samsung, Micron and SK Hynix are safe, will not be replaced by acoustic delay lines
// in air :-)
// heheheh

// How it works:
//
// This is a acoustic delay-line memory in a 1950s style. Basically, I have the computer in a
// rectangular room that’s about 4 meters by 3 meters or something like that, and I have the
// speakers pointing along the longer side of the rectangle high with a clear reflection path
// on the oposite side of the room wall.
//
// My acoustic delay-line memory is only 1 bit.
//
// Basically, the process is as follows:
//
// 3.5 meters, 7 meters at 343 m/s at 48 kHz
//
// 1. I inject bit 0 into the memory.
//
// 2. I generate a signal with chirp_A (for bit 0)
//
// LOOP:
//
//    3. I capture a buffer of 128 samples from the microphone, which I append to a history buffer.
//
//    4. I correlate with the two chirps with the input signal to determine which bit was transmitted,
//       chirp_A ( bit 0 ) or chirp_B ( bit 1 ).
//
//    5. Print out the bit in the 1 bit memory.
//
//    5. if new_bit_from_keyboard:
//       I check if I have any bit on the keyboard to inject into the output; if I do, I pause for
//       65 ms ( Room dependent ) to let the reverberation (echoes) die out and inject the chirp_A
//       or chirp_B signal depending on the bit.
//
//    6. else, I send the same thing I received with no delay, but with chirp detection and regeneration
//       to avoid feedback loops.:
//       Depending on the bit received, I send the corresponding chirp through the speaker to perpetuate
//       the acoustic memory. Because the memory is the bits that are “in flight” in this room of mine.
//
// And in this way I have implemented a 1-bit acoustic memory, and according to my daughter it
// makes an insanely awful racket :-)
// But I find it really cool when I fineally could make it work.
//
// This is an acoustic delay line, but instead of being in a mercury tube (because the speed of sound is
// slower in mercury, a very dense liquid, and you can fit more bits), it’s in the air inside the
// room—bits are “in flight” which is much better for your health than mercury, hehehhehe.
//


package main

import "core:fmt"
import "core:math"
import "core:mem"
import "core:os"
import "base:intrinsics"
import "core:time"
import "core:thread"
import ma "vendor:miniaudio"

SAMPLE_RATE     :: 48000
CHANNELS        :: 1
CHIRP_MS        :: 4.0
CHIRP_SAMPLES   :: int( SAMPLE_RATE * ( CHIRP_MS / 1000.0 ) )

// Delay before regenerating - The Processing Time
TX_DELAY_MS      :: 4.0
TX_DELAY_SAMPLES :: int( SAMPLE_RATE * ( TX_DELAY_MS / 1000.0 ) )

// Refactory period - The Stop Correlation / Echo Killer
// After we stop speaking, how long do we plug our ears?
// 65 ms is safe to kill room reverb.
POST_TX_BLINDNESS_MS :: 65.0  // 30
POST_TX_SAMPLES      :: int( SAMPLE_RATE * ( POST_TX_BLINDNESS_MS / 1000.0 ) )

// Injection blindness - When user types a key
INJECTION_BLINDNESS_MS  :: 40.0
INJECTION_BLIND_SAMPLES :: int( SAMPLE_RATE * ( INJECTION_BLINDNESS_MS / 1000.0 ) )

// Threasholds - Equalized
THRESHOLD_0       :: 0.12
THRESHOLD_1       :: 0.12
INPUT_GAIN        :: 40.0

FREQ_0_START    :: 5000.0
FREQ_0_END      :: 6000.0
FREQ_1_START    :: 6000.0
FREQ_1_END      :: 7000.0

// Global Volatile State just for communication between threads
bit_last_state    : int = 0
bit_can_be_readed : int = 0

Engine :: struct {

    device      :     ma.device,

    // Chirp Data
    chirp_0_sin : [ CHIRP_SAMPLES ]f32,
    chirp_0_cos : [ CHIRP_SAMPLES ]f32,
    chirp_1_sin : [ CHIRP_SAMPLES ]f32,
    chirp_1_cos : [ CHIRP_SAMPLES ]f32,
    chirp_0_raw : [ CHIRP_SAMPLES ]f32,
    chirp_1_raw : [ CHIRP_SAMPLES ]f32,

    // Buffers
    input_history : [ CHIRP_SAMPLES * 2 ]f32,
    history_pos   : int,
    play_queue    : [ 48000 ]f32,
    write_cursor  : int,
    read_cursor   : int,

    // Counters
    samples_since_last_detect : int, // Acts as our "Blindness" timer when negative
    peak_correlation          : f32,

    // State Machine
    user_request_bit : int,
    pending_bit      : int,
    tx_timer         : int,
    is_waiting_to_tx : bool,

    // Safety
    safety_blind_timer : int,
}

g_engine : Engine

generate_chirps :: proc ( eng : ^Engine ) {

    T := f32( CHIRP_MS ) / 1000.0

    // Bit 0
    k0 := ( FREQ_0_END - FREQ_0_START ) / T
    for i in 0 ..< CHIRP_SAMPLES {

        t := f32( i ) / f32( SAMPLE_RATE )
        arg    := 2.0 * math.PI * ( FREQ_0_START * t + ( k0 / 2.0 ) * t * t )
        window := 0.5 * ( 1.0 - math.cos( 2.0 * math.PI * f32( i ) / f32( CHIRP_SAMPLES - 1 ) ) )
        eng.chirp_0_sin[ i ] = math.sin( arg ) * window
        eng.chirp_0_cos[ i ] = math.cos( arg ) * window
        eng.chirp_0_raw[ i ] = eng.chirp_0_sin[ i ]
    }

    // Bit 1
    k1 := ( FREQ_1_END - FREQ_1_START ) / T
    for i in 0 ..< CHIRP_SAMPLES {

        t := f32( i ) / f32( SAMPLE_RATE )
        arg := 2.0 * math.PI * ( FREQ_1_START * t + ( k1 / 2.0 ) * t * t )
        window := 0.5 * ( 1.0 - math.cos( 2.0 * math.PI * f32( i ) / f32( CHIRP_SAMPLES - 1 ) ) )
        eng.chirp_1_sin[ i ] = math.sin( arg ) * window
        eng.chirp_1_cos[ i ] = math.cos( arg ) * window
        eng.chirp_1_raw[ i ] = eng.chirp_1_sin[ i ]
    }
}

calc_iq_correlation :: proc "contextless" ( signal  : [ ]f32,
	                                        ref_sin : [ ]f32,
											ref_cos : [ ]f32 ) ->
                                            f32 {

    dot_sin : f32 = 0.0
    dot_cos : f32 = 0.0
    for i in 0 ..< len( signal ) {

        dot_sin += signal[ i ] * ref_sin[ i ]
        dot_cos += signal[ i ] * ref_cos[ i ]
    }
    mag := math.sqrt( dot_sin * dot_sin + dot_cos * dot_cos )
    return mag / ( f32( len( signal ) ) * 0.5 ) * 2.0
}

data_callback :: proc "c" ( p_device    : ^ma.device,
	                        p_output    : rawptr,
							p_input     : rawptr,
						    frame_count : u32) {

    engine := ( ^Engine )( p_device.pUserData )
    if engine == nil {

    	return
    }

    input_f32  := ( [ ^ ]f32 )( p_input )
    output_f32 := ( [ ^ ]f32 )( p_output )
    frames     := int(frame_count)

    for i in 0 ..< frames {

        // User injection
        user_req := intrinsics.volatile_load( & engine.user_request_bit )
        if user_req != -1 {

            if user_req == 99 {

                 mem.set( & engine.play_queue, 0, size_of( engine.play_queue ) )
                 engine.read_cursor      = engine.write_cursor
                 engine.is_waiting_to_tx = false
            } else {

                engine.pending_bit      = user_req
                engine.tx_timer         = 0
                engine.is_waiting_to_tx = true

                mem.set( & engine.input_history, 0, size_of( engine.input_history ) )
                engine.safety_blind_timer        = INJECTION_BLIND_SAMPLES
                engine.samples_since_last_detect = 0
            }

            intrinsics.volatile_store( &engine.user_request_bit, -1 )
        }

        // Input
        sample := input_f32[ i ] * INPUT_GAIN
        if sample > 1.0 {

        	sample = 1.0
        }
        if sample < -1.0 {

        	sample = -1.0
        }

        engine.input_history[ engine.history_pos ] = sample
        engine.history_pos = ( engine.history_pos + 1 ) % len( engine.input_history )
        engine.samples_since_last_detect += 1

        if engine.safety_blind_timer > 0 {

            engine.safety_blind_timer -= 1
        }

        // Detection
        // Must not be transmitting, must not be blind, must have passed min delay.
        if !engine.is_waiting_to_tx &&

           engine.safety_blind_timer == 0 &&

           engine.samples_since_last_detect > CHIRP_SAMPLES {

            temp_buf : [ CHIRP_SAMPLES ]f32
            curr := engine.history_pos
            for j in 0 ..< CHIRP_SAMPLES {

                idx := ( curr - CHIRP_SAMPLES + j + len( engine.input_history ) ) % len( engine.input_history )
                temp_buf[ j ] = engine.input_history[ idx ]
            }

            corr0 := calc_iq_correlation( temp_buf[ : ], engine.chirp_0_sin[ : ], engine.chirp_0_cos[ : ] )
            corr1 := calc_iq_correlation( temp_buf[ : ], engine.chirp_1_sin[ : ], engine.chirp_1_cos[ : ] )

            if corr0 > engine.peak_correlation {

            	engine.peak_correlation = corr0
            }
            if corr1 > engine.peak_correlation {

            	engine.peak_correlation = corr1
            }

            detected_val := -1

            // '0' must be dominant to win, '1' must be dominant to win.
            if corr0 > THRESHOLD_0 && corr0 > (corr1 * 1.2) {

                detected_val = 0
            } else if corr1 > THRESHOLD_1 && corr1 > (corr0 * 1.1) {

                detected_val = 1
            }

            if detected_val != -1 {

                if read_volatile( & bit_can_be_readed ) == 0 {

                    write_volatile( & bit_last_state, detected_val )
                    write_volatile( & bit_can_be_readed, 1 )
                }

                // regenerate Loop
                engine.pending_bit               = detected_val
                engine.tx_timer                  = TX_DELAY_SAMPLES        // Wait 4ms before sending
                engine.is_waiting_to_tx          = true
                engine.samples_since_last_detect = 0
            }
        }

        // Timer and transmitssion
        if engine.is_waiting_to_tx
        {
            engine.tx_timer -= 1

            if engine.tx_timer <= 0 {

                // Send the chirp
                queue_chirp( engine, engine.pending_bit )
                engine.is_waiting_to_tx = false

                // POST-TX Blindness
                // We set this to a negative value.
                // The detector only runs when it is > CHIRP_SAMPLES.
                // So we effectively disable detection for : CHIRP_LEN + REFLECTION_TIME
                engine.samples_since_last_detect = -POST_TX_SAMPLES
            }
        }

        // Playback
        if engine.read_cursor != engine.write_cursor {

            output_f32[ i ]    = engine.play_queue[ engine.read_cursor ]
            engine.read_cursor = ( engine.read_cursor + 1 ) % len( engine.play_queue )
        } else {

            output_f32[ i ] = 0.0
        }
    }
}

queue_chirp :: proc "contextless" ( eng : ^Engine,
	                                bit : int ) {

    source := ( bit == 0 ) ? eng.chirp_0_raw : eng.chirp_1_raw
    for i in 0 ..< CHIRP_SAMPLES {

        eng.play_queue[ eng.write_cursor ] = source[ i ]
        eng.write_cursor = ( eng.write_cursor + 1 ) % len( eng.play_queue )
    }
}

input_thread_proc :: proc ( t : ^thread.Thread ) {

    b : [ 1 ]byte
    for {
        _, _ = os.read( os.stdin, b[ : ] )
        if b[ 0 ] == '0' {

            fmt.println( ">>> REQUEST : Inject 0" )
            intrinsics.volatile_store( & g_engine.user_request_bit, 0 )
        } else if b[ 0 ] == '1' {

            fmt.println( ">>> REQUEST : Inject 1" )
            intrinsics.volatile_store( & g_engine.user_request_bit, 1 )
        } else if b[ 0 ] == 'x' {

            fmt.println( ">>> RESET SILENCE" )
            intrinsics.volatile_store( & g_engine.user_request_bit, 99 )
        }
    }
}

main :: proc ( ) {

    deviceConfig := ma.device_config_init( ma.device_type.duplex )
    deviceConfig.capture.pDeviceID      = nil
    deviceConfig.capture.format         = ma.format.f32
    deviceConfig.capture.channels       = CHANNELS
    deviceConfig.playback.pDeviceID     = nil
    deviceConfig.playback.format        = ma.format.f32
    deviceConfig.playback.channels      = CHANNELS
    deviceConfig.sampleRate             = SAMPLE_RATE
    deviceConfig.dataCallback           = data_callback
    deviceConfig.pUserData              = & g_engine

    // Low latency
    deviceConfig.periodSizeInFrames     = 128

    g_engine.user_request_bit = -1
    g_engine.is_waiting_to_tx = false

    generate_chirps( & g_engine )

    if ma.device_init( nil, & deviceConfig, & g_engine.device ) != .SUCCESS {

        fmt.println( "ERROR : Failed to open device." )
        return
    }

    if ma.device_start( & g_engine.device ) != .SUCCESS {

        fmt.println( "ERROR : Failed to start device." )
        return
    }

    t := thread.create( input_thread_proc )
    thread.start( t )

    fmt.println( "===> Acoustic Memory" )
    fmt.println( "[ 0 ] Inject Bit 0 | [ 1 ] Inject Bit 1 | [ x ] Silence" )

    time.sleep( 1 * time.Second )
    intrinsics.volatile_store( & g_engine.user_request_bit, 1 )

    for {

        if read_volatile( & bit_can_be_readed ) == 1 {

            val := read_volatile( & bit_last_state )
            write_volatile( & bit_can_be_readed, 0 )
            fmt.printf( "MEMORY: [ %d ]  ( Peak: %.4f )\n", val, g_engine.peak_correlation )
            g_engine.peak_correlation = 0.0
        }
        time.sleep( 1 * time.Millisecond )
    }

    ma.device_uninit( & g_engine.device )
}

write_volatile :: proc "contextless" ( address: ^int, value: int ) {

    intrinsics.volatile_store( address, value )
}

read_volatile :: proc "contextless" ( address : ^int ) -> int {

    return intrinsics.volatile_load( address )
}
