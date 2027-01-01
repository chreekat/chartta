-- | A drawing of the core's as Android can show it: Drawing.java.
module Phone.Drawing (drawingFor) where

import JNI (Env, Object, Value (..))
import JNI qualified

import Chartta.Drawing (Shape, encode)

-- | For showing in this view.
drawingFor :: Env -> Object -> [Shape] -> IO Object
drawingFor env view shapes = do
    let (numbers, texts) = encode shapes
    context <- JNI.call env view "getContext" "()Landroid/content/Context;" []
    numbers' <- JNI.doubles env numbers
    texts' <- JNI.array env "java/lang/String" =<< traverse (JNI.string env) texts
    JNI.new
        env
        "net/chreekat/chartta/haskell/Drawing"
        "(Landroid/content/Context;[D[Ljava/lang/String;)V"
        [L context, L numbers', L texts']
