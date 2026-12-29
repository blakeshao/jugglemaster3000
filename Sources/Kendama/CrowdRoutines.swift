extension Spectator {
    // The long, deadpan holds are interrupted by a few quick poses.
    static let schoolRoutines: [[Int]] = [
        [0,0,1,0,0,2,2,3,3,3,4,4,4,4,4,5,6,6,0,0],         // bubblegum
        [0,0,1,1,2,3,4,4,4,4,5,5,3,2,1,0,0,0],             // yawn
        [0,1,2,3,4,4,5,6,2,3,4,5,6,1,0,0],                 // keep-ups
        [0,0,1,2,2,3,3,4,4,4,5,5,5,5,6,0,0,0,0],           // nod off
        [0,1,2,1,2,3,3,3,4,5,5,5,4,0,0,0,1]                // handheld game
    ]

    static func schoolkid(_ variant: Int, _ frame: Int) -> DotGrid {
        var art = DotGrid(Spectator.pupil.canvas())
        let sleepy = variant == 3 && (2...5).contains(frame)
        let yawn = variant == 1 && frame >= 3
        let kick = variant == 2 && (2...4).contains(frame)
        let lifted = yawn || kick || (variant == 3 && frame == 6)
        let top = sleepy ? 4 : (lifted ? 1 : 2)

        // Tiny loafers, knee socks, sailor collar and a boxy randoseru.
        art.stamp("""
        .RRRRRRRRR
        RRWRNWNNRR
        RRNRWRWRNR
        RRSNRRRNSS
        .RNNNNNNN
        """, 5, 10)
        if variant == 1 || variant == 3 { art.stamp("NNNNNNNNN", 6, 14) }
        art.stamp("WW\nKKK", 7, 15)
        if kick { art.stamp("..KK\nWWKK", 12, 14) }
        else { art.stamp("WW\nKKK", 11, 15) }

        // Wide yellow safety hat, bowl cut and a face bigger than the uniform.
        art.stamp("""
        ....YYYYY
        ..YYYYWYYYY
        .YYYOOOOOYYY
        YYYYYYYYYYYYY
        .KKSKKSKKSKK
        .KSSSSSSSSSK
        .KSKKSSSKKSK
        .SPPSSSSSPPS
        ..KSSSKSSSK
        """, 4, top)
        if variant == 1 || variant == 3 {
            art.stamp(".R\nKK\nK", 4, top + 6)
            art.stamp("R\nKK\n.K", 15, top + 6)
        }
        let mouth = top + 8
        if frame == 1 { art.stamp("KSSSSSK", 7, top + 6) }
        switch variant {
        case 0:
            let gum = ["", "", "PP", ".PP.\nPWPP\nPPPP\n.PP",
                       "..PPP\n.PWWPP\nPWWPPPP\nPWPPPPP\nPPPPPPP\n.PPPPP\n..PPP",
                       "P..P..P\n.P...P\n...W...P\n.P...P\nP..P..P", "P..P\n..P"]
            art.stamp(gum[frame], 12, mouth - [0,0,0,1,3,2,1][frame])
        case 1:
            if frame >= 2 { art.stamp("SS\n.SN", 12, mouth + 1) }
            if yawn {
                art.stamp("KKKSSSKKK", 6, top + 6)
                art.stamp(frame == 4 ? "KKK\nKPK\n.P." : "KK\nKP", 9, mouth - 1)
                art.stamp("SS\n.SSN\n...N", 11, mouth)
                if frame == 4 { art.stamp(".C..C\nC..C", 17, top + 5) }
            }
        case 2:
            let ballY = [13,14,11,7,4,7,11][frame]
            art.stamp(".WW.\nWKKW\nWKKW\n.WW.", 17, ballY)
            if frame == 2 { art.stamp(".Y.Y\n..Y", 15, 15) }
        case 3:
            if sleepy {
                art.stamp("KKKSSSKKK", 6, top + 6)
                art.stamp("CC\n.C", 12, mouth)
                if frame >= 3 { art.stamp("CCC\n.C\nCCC", 17, 6) }
                if frame >= 4 { art.stamp("CCCC\n..C\n.C\nCCCC", 18, 5 - frame) }
            }
            if frame == 6 { art.stamp(".Y\n.Y\n.Y\n..\n.Y", 18, 1) }
        default:
            art.stamp("SSKKKKKSS\n.SKCCCKS\n..KKKKK", 6, 11)
            if frame == 1 || frame == 3 { art.stamp("S", 8, 12) }
            if frame == 2 || frame == 4 { art.stamp("S", 12, 12) }
            if frame >= 4 { art.stamp(frame == 5 ? ".Y.\nYWY\n.Y." : "Y", 16, 8) }
        }
        return art
    }
}

extension Spectator {
    // The first three poses clap. Each man then loses his balance in his own way.
    static let officeRoutines: [[Int]] = [
        [0,1,2,2,1,2,0,3,4,5,5,6,6,6,5,4,3,7,7,0],
        [0,0,1,2,1,0,4,4,5,5,6,6,5,4,7,7,7,3],
        [0,1,2,1,2,0,7,4,4,5,6,5,6,5,6,5,4,3,3,0,0],
        [0,1,2,2,3,4,5,5,6,6,4,5,6,6,6,5,4,7,0],
        [0,2,1,2,0,3,3,4,5,6,6,6,5,4,3,7,7]
    ]

    static func salaryman(_ variant: Int, _ frame: Int) -> DotGrid {
        var art = DotGrid(Spectator.salaryman.canvas())
        let stunt = (4...6).contains(frame)
        let reach = stunt ? frame - 3 : 0
        let hiccup = frame == 7
        let crouch = frame == 3

        // Flat on his back, feet still pedalling and stars trading places.
        if variant == 2 && frame >= 5 && !hiccup {
            art.stamp("""
            ..KKRRKK
            .KKKRRSSS
            KKKKRRSPKSS
            KKKSRRSPSSSWWWWWWNNNNN
            KKSSRRSSSKSWRRRRWNNNNNN
            KKSSRRSSSKSWWSWWWNNNNN
            KKSSRRSPSSSWSSWWWNNNNNNN
            .KKKRRSPKSWWWWWWWNNNNNNN
            ..KKRRSSS
            """, 2, 15)
            art.stamp("KKKK\n.KNN\n..NN\n..NN\n..NN", frame == 5 ? 19 : 22, 13)
            art.stamp(".Y.\nYWY\n.Y.", frame == 5 ? 5 : 11, 10)
            art.stamp(".Y.\nYYY\n.Y.", frame == 5 ? 12 : 4, 12)
            return art
        }

        let lean = stunt ? [-1, -1, -2, 1, 1][variant] * reach : hiccup ? 3 : 0
        let shoulder = 15 + lean
        let head = shoulder + lean
        let y = crouch ? 15 : hiccup ? 12 : 13
        let kick = stunt && (variant == 0 || variant == 4)
        if kick {
            art.stamp("NNN\nNNN\n.NN\nKKK", 11, 20)
            art.stamp(".........KK\n.....NNNNKK\n.NNNNNNNNN\nNNNNN", 16, 20 - reach)
        } else {
            art.stamp("NNN...NNN\nNN.....NN\nNN.....NN\nKKK...KKK", 11, 20)
        }
        // The waist stays over the shoes while the collar lurches sideways.
        for row in y...20 {
            let center = 15 + lean * (20 - row) / (20 - y)
            art.stamp(row >= 19 ? "NNNNNNNNN" : "WWWWRWWWW", center - 4, row)
        }
        if stunt { art.stamp("RRR\n..RRRR", shoulder, y + 2, mirror: lean > 0) }
        art.stamp("""
        ...NNNNN
        .KKKKKKKKK
        KKSSSSSSSKK
        RRRRRRRRRRR
        KSSSSSSSSSK
        SKKSSSSSKKS
        SPPPSPSSPPS
        .SSKKKKKSS
        .SSWPPPWSS
        ..SSSSSSS
        """, head - 5, y - 10)
        switch variant {
        case 1: art.stamp("SSSSS\nSSSSSSS", head - 3, y - 10)
        case 2: art.stamp("AA....AA\n.AA..AA", head - 4, y - 9)
        case 3: art.stamp("KKK\n.KKKK\n..KKKK", head - 4, y - 12)
        case 4: art.stamp("..KK.KK\n.KKKKKKK", head - 4, y - 11)
        default: break
        }
        art.stamp(stunt ? "R...R\n.RRRRR\nRRR" : "RRR\n.RR\nR", head - (stunt ? 9 : 7), y - 7)
        if stunt {
            art.stamp("KSKSSSKSK\nSKSSSSSKS\nKPKSPPKPK", head - 4, y - 6)
            art.stamp("KKKKK\nKPPPK\n.PPP", head - 2, y - 3)
        }
        switch frame {
        case 0:
            art.stamp("SS...............SS\nSSW.............WSS\n.WWWW.........WWWW\n...WW.........WW", 6, 12)
        case 1:
            art.stamp("..SS.....SS\n.WSS.....SSW\nWWW.......WWW", 9, 13)
        case 2:
            art.stamp("Y..Y.......Y..Y\n.Y..Y.....Y..Y\n..Y..SSSSS..Y\n...WWSSSSSWW\n....WWWWWWW", 8, 11)
        case 3:
            art.stamp("WW.......WW\n.WSS...SSW\n..SS...SS", 10, 16)
        case 7:
            art.stamp("WW.........WW\nSS.........SS", shoulder - 6, y)
            art.stamp("SSSSS\n.SKS\n.SSS", head - 2, y - 3)
            art.stamp(".CC.\nC..C\n.CC", head + 5, 1)
            art.stamp("C.C\n.C.", head + 5, 6)
        default:
            // Fling one arm up. The other carries a prop or flails for balance.
            art.stamp("SS\nSSW\n.WWW\n..WWW\n...WW", shoulder - 8, y - 4)
            switch variant {
            case 0: // High kick with a windmilling arm.
                art.stamp("...SS\n..WSS\n.WWW\nWWW", shoulder + 4, y - reach)
                art.stamp("Y..Y\n.YY", 24, 13 - reach)
            case 1: // Raise a foaming mug and slosh the top off.
                art.stamp("....SS\n..WWSS\nWWWW", shoulder + 4, y - 2)
                art.stamp(".WWW\nWWWWW\nWZYZWAA\nWZYZW.A\nWZZZWAA\n.WWW", shoulder + 7, y - 7)
                if reach > 1 { art.stamp(".W..W\nW..W..Z", 21, 7 - reach * 2) }
            case 2: // The last moment before falling over.
                art.stamp("........SS\n....WWWWSS\nWWWWW", shoulder + 4, y - 2)
                art.stamp("C.C\n.C.", 19, 6)
            case 3: // Karaoke.
                art.stamp(".AAA\n.AKK\n..KK\n...SS\n...SSW\n...WWW", head + 2, y - 3)
                art.stamp("..CC\n..C\n..C\nCCC\nCC", 4 + reach, 8 - reach * 2)
                if reach == 3 { art.stamp("..PP\n..P\nPPP", 1, 6) }
            default: // Swing a briefcase overhead.
                art.stamp("...SS\n..WSS\n.WWW\nWWW", shoulder + 4, y - 3)
                art.stamp("NNNNNNNN\nKKKKKKKK\nNNNYYNNN\nKKKKKKKK\n..KKKK", shoulder + 4, y - 8)
            }
        }
        return art
    }
}

extension Spectator {
    static func dogTrick(_ frame: Int) -> DotGrid {
        var art = DotGrid(Spectator.dog.canvas())
        switch frame {
        case 5...7:
            // The ears fold under the chin as the paws pedal overhead.
            let legs = frame == 5 ? "..WW..WW" : "WW\n.WO...WWW\n..WO..WO"
            art.stamp(legs, 3, frame == 5 ? 8 : 6, mirror: frame == 7)
            art.stamp("""
            ...........P.WKK
            ..OOOOOOORWWWWW
            .O.OHHOOORWWOWO
            O..OHHOOORWKOKO
            .OO.OOOOOROOOOO
            .....WWWWWH..H
            """, 1, 9)
        case 8, 9:
            art.stamp("""
            .OO
            O.O
            .OO
            ..OO
            ..OOOH.H....H
            ..OHOHOHO..OH
            ..OOOOOHHOOOH
            ..W.WWOROWOWO
            ..W..WWRWKOKW
            .WW..WWWWWWWKK
            """, 1, 5)
            if frame == 9 { art.stamp("C.C\n.C.", 16, 11) }
        default:
            art.stamp("""
            H....H
            HO..OH
            HOOOOH
            OOWOOWO
            OOKOOKO
            OWWWWWWKK
            ORRRRWW
            OOWWWP
            HOOWW
            HOOWW
            OOWWW
            OOWWW
            OOWWWW
            """, 6, 1)
            art.stamp("OO..OO\n.OOOO\n.WW.WWW", 2, 12)
            art.stamp(frame == 10 ? "OOOWW\n.OO.WW" : "...WW\nOOWW\n.OOWW", 10, frame == 10 ? 9 : 7)
        }
        return art
    }
}
