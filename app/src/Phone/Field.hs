-- | Where the user types what a prompt asks for: Field.java, over the drawing.
module Phone.Field (Field (..), heard, create, present, refuse) where

import Data.Foldable (for_)
import Data.Int (Int32)
import Data.Text (Text)
import JNI (Env, Object, Value (..))
import JNI qualified

import Chartta.Drawing (Rect (..), letterSize)
import Chartta.Look (Color (..))
import Chartta.PointPage (Keys (..), TextPrompt (..))

newtype Field = Field Object

-- | What the user entered, if that is what Field.java told by this number.
heard :: Env -> Int32 -> Object -> IO (Maybe Text)
heard env number told = case number of
    30 -> Just <$> JNI.text env told
    _ -> pure Nothing

-- | For an activity.
create :: Env -> Object -> IO Field
create env activity =
    Field
        <$> ( JNI.keep env
                =<< JNI.new env "net/chreekat/chartta/haskell/Field" "(Landroid/content/Context;)V" [L activity]
            )

-- | Has it be there for this prompt, in this color, or be gone, given for what
-- it was there before. A new prompt starts afresh.
present :: Env -> Field -> Maybe (Rect, TextPrompt) -> Maybe (Rect, TextPrompt) -> Color -> IO ()
present env (Field view) before now (Color color) = case now of
    Nothing -> for_ before (\_ -> JNI.run env view "away" "()V" [])
    Just (rect, asked) -> do
        JNI.run
            env
            view
            "place"
            "(DDDDDI)V"
            [ D rect.left
            , D rect.top
            , D (rect.right - rect.left)
            , D (rect.bottom - rect.top)
            , D letterSize
            , I (fromIntegral color)
            ]
        if fmap ((.prompt) . snd) before == Just asked.prompt
            then pure ()
            else do
                text <- JNI.string env asked.initial
                JNI.run
                    env
                    view
                    "ask"
                    "(Ljava/lang/String;IZ)V"
                    [L text, I (fromIntegral asked.limit), Z (asked.keys == Digits)]

-- | Shows that what was entered won't do.
refuse :: Env -> Field -> IO ()
refuse env (Field view) = JNI.run env view "refuse" "()V" []
