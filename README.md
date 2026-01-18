# Making RAM at home 1 bit memory acoustic delay line in odin
I really fun idea that came to me some time ago, to try to make a 1 bit acoustic delay line memory with bits in flight in the air 40's and 50's style.

## Description
The idea is to use sound chirp signals in the air to represent memory bits come to me many time ago when I read how the RAMs from the 40's and 50's worked with mercury tubes that have a denser mediums and that have slower sound velocity and that alow for more bits in transit in each instante. As you can imagine this is just a fun thing to do, and it works and at least in the forsing future the memory fabs of Samsung, Micron and SK Hynix are safe, and will not be replaced by acoustic delay lines in air :-) heheheh <br>
<br>
The parameters are tunned for my room a room with 4 meters by 3 meters or something like that. For a diferente room you may have to change some parameters and adjust the volume for your speakers, microphone and room.  But for my room this works quite well.

## How it works
This is a acoustic delay-line memory in a 1940 or 1950s style. Basically, I have the computer in a rectangular room that’s about 4 meters by 3 meters or something like that, and I have the speakers pointing along the longer side of the rectangle high with a clear reflection on the oposite side of the room wall. <br>
<br>
My acoustic delay-line memory is only 1 bit.

```
Basically, the process is as follows:

3.5 meters, 7 meters at 343 m/s at 48 kHz

1. I inject bit 0 into the memory.

2. I generate a signal with chirp_A (for bit 0)

LOOP:

   3. I capture a buffer of 128 samples from the microphone,
      which I append to a history buffer.

   4. I correlate with the two chirps with the input signal
      to determine which bit was transmitted, chirp_A ( bit 0 )
      or chirp_B ( bit 1 ).

   5. Print out the bit in the 1 bit memory.

   6. if new_bit_from_keyboard:
      I check if I have any bit on the keyboard to inject
      into the output; if I do, I pause for 65 ms 
      ( Room dependent ) to let the reverberation ( echoes )
      die out and inject the chirp_A or chirp_B signal
      depending on the bit.

   7. else, I send the same thing I received with no delay,
      but with chirp detection and regeneration to avoid
      feedback loops.:
      Depending on the bit received, I send the corresponding
      chirp through the speaker to perpetuate the acoustic
      memory. Because the memory is the bits that are
      “in flight” in this room of mine.

```

And in this way I have implemented a 1-bit acoustic memory, and according to my daughter it makes an insanely awful racket :-) <br>
But I find it really cool when I fineally could make it work. <br>
<br>
This is an acoustic delay line, but instead of being in a mercury tube (because the speed of sound is slower in mercury, a very dense liquid, and you can fit more bits), it’s in the air inside the room bits are “in flight” which is much better for your health than mercury, <br> hehehhehe.

## How to compile and run

```
# if you see "Could not find the compiled miniaudio library", run:

make -C "$(odin root)/vendor/miniaudio/src"


make clean
make 
make run

```

## License
MIT Open Source License

## Have fun
Best regards, <br>
Joao Carvalho
